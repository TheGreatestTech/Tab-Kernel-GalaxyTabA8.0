#!/usr/bin/env bash
# =============================================================================
#  Tab-Kernel build
#  Device : Samsung Galaxy Tab A 8.0 LTE (SM-T357W, gt58ltebmc, MSM8916)
#  Kernel : 3.10.108, LineageOS 18.1, ARM32 non-LPAE
#
#  Assumes the kernel source (including the BakaSU submodule) is checked out
#  at $SRC.  The GitHub workflow does that; locally, clone
#  MSM8916-Kernel-3.10 into source/ first (see README.md).
#
#  Produces in $OUT:
#    TabKernel-<version>-<stamp>-boot.img     full boot image (TWRP: Install Image)
#    SHA256SUMS, build-info.txt, build.log, release-body.md
#    kernel.config, dt.img, arch/arm/boot/{zImage,Image}
#    vendor/{init.qcom.post_boot.sh,apply-vendor-patch.sh}
# =============================================================================
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." >/dev/null 2>&1 && pwd)"
SRC="${SRC:-$ROOT/source}"
OUT="${OUT:-$ROOT/out}"
TC="${TC:-$ROOT/toolchains/linaro-arm-eabi-4.9}"
JOBS="${JOBS:-$(nproc 2>/dev/null || echo 4)}"
BUILD_STAMP="${BUILD_STAMP:-$(date -u +%Y%m%d-%H%M%S)}"
KERNEL_NAME="TabKernel"
DEFCONFIG="msm8916_sec_gt58ltebmc_eur_defconfig"
BASE_DEFCONFIG="msm8916_sec_defconfig"
PAGE_SIZE=2048
CROSS="arm-eabi-"
REFERENCE_BOOT="$ROOT/reference/boot.img"
MAKE_BOOTIMG="$ROOT/scripts/make_bootimg.py"
RELEASE_TEMPLATE="$ROOT/release-body.md"
VENDOR_DIR="$ROOT/vendor"
# "kernelsu.preinit=0" is what the verified device image uses.  Note that the
# real module parameter is "preinit"; the prefix is tolerated and is a no-op,
# but it is kept so CI and local builds produce the same cmdline.
BOOT_CMDLINE_EXTRA="${BOOT_CMDLINE_EXTRA:-kernelsu.preinit=0}"

# All three paths have to be absolute.  kbuild resolves a relative O=
# against the *source* tree, so "make -C source O=out" writes the objects
# into source/out while the rest of this script reads out/ - the config
# would appear to be missing and the build would fail.
abspath() {
    case "$1" in
        /*) printf '%s\n' "$1" ;;
        *)  printf '%s\n' "$PWD/$1" ;;
    esac
}
SRC="$(abspath "$SRC")"
OUT="$(abspath "$OUT")"
TC="$(abspath "$TC")"

LOG="$OUT/build.log"
START="$(date +%s)"

export TZ="${TZ:-UTC}"
export ARCH=arm
export SUBARCH=arm
export CROSS_COMPILE="$TC/bin/$CROSS"
export PATH="$TC/bin:$PATH"
export KBUILD_BUILD_USER="${KBUILD_BUILD_USER:-thegreatesttech1}"
export KBUILD_BUILD_HOST="${KBUILD_BUILD_HOST:-github-actions}"
export KBUILD_BUILD_VERSION="${KBUILD_BUILD_VERSION:-1}"

# 3.10's Makefile treats a bare "-std=gnu89" in MAKEFLAGS as "make -s" and
# silences every CC line.  The long form --std=gnu89 does not match the
# $(filter s% -s%,...) test.  -fcommon is required with GCC 4.9.
HOSTCFLAGS_VALUE="-Wall -Wmissing-prototypes -Wstrict-prototypes -O2 -fomit-frame-pointer --std=gnu89 -fcommon"
MAKE_ARGS=(ARCH=arm CROSS_COMPILE="$TC/bin/$CROSS" "HOSTCFLAGS=$HOSTCFLAGS_VALUE")

mkdir -p "$OUT"
# Keep the complete console output in build.log as well as in the CI log.
exec > >(tee "$LOG") 2>&1

die()  { printf 'error: %s\n' "$*" >&2; exit 1; }
info() { printf '\n==> %s\n' "$*"; }
ok()   { printf '  ok: %s\n' "$*"; }

require_config() {
    grep -qx "$1" "$OUT/.config" || die "config: expected $1"
}
forbid_config() {
    if grep -qx "$1" "$OUT/.config"; then
        die "config: $1 must not be set"
    fi
}

# --- preflight ---------------------------------------------------------------
[[ -f "$SRC/Makefile" ]] || die "kernel source not found at $SRC"
[[ -f "$SRC/arch/arm/configs/$BASE_DEFCONFIG" ]] \
    || die "missing $BASE_DEFCONFIG"
[[ -f "$SRC/arch/arm/configs/$DEFCONFIG" ]] \
    || die "missing $DEFCONFIG"
[[ -x "$TC/bin/${CROSS}gcc" ]] || die "toolchain not found at $TC/bin/${CROSS}gcc"
[[ -x "$SRC/tools/dtbTool" ]] || die "missing $SRC/tools/dtbTool"
[[ -f "$REFERENCE_BOOT" ]] || die "missing reference boot image $REFERENCE_BOOT"
[[ -f "$MAKE_BOOTIMG" ]] || die "missing $MAKE_BOOTIMG"
[[ -f "$RELEASE_TEMPLATE" ]] || die "missing $RELEASE_TEMPLATE"
[[ -f "$VENDOR_DIR/init.qcom.post_boot.sh" ]] \
    || die "missing patched vendor script"
[[ -f "$VENDOR_DIR/apply-vendor-patch.sh" ]] \
    || die "missing vendor patch installer"
for tool in make bc bison flex perl python3 cpio gzip xz awk sed grep find git; do
    command -v "$tool" >/dev/null 2>&1 || die "missing required tool: $tool"
done

TOOLCHAIN_VERSION="$("$TC/bin/${CROSS}gcc" --version | head -n1)"
KERNEL_COMMIT="$(git -C "$SRC" rev-parse --short=12 HEAD 2>/dev/null || echo unknown)"
if [[ "$KERNEL_COMMIT" != unknown ]] \
    && [[ -n "$(git -C "$SRC" status --porcelain 2>/dev/null)" ]]; then
    KERNEL_COMMIT="$KERNEL_COMMIT-dirty"
fi

info "Build configuration"
printf '  source    : %s\n' "$SRC"
printf '  output    : %s\n' "$OUT"
printf '  config    : %s + %s\n' "$BASE_DEFCONFIG" "$DEFCONFIG"
printf '  toolchain : %s\n' "$TOOLCHAIN_VERSION"
printf '  commit    : %s\n' "$KERNEL_COMMIT"
printf '  stamp     : %s\n' "$BUILD_STAMP"
printf '  jobs      : %s\n' "$JOBS"

# --- configure ---------------------------------------------------------------
info "Generating .config"
defconfig_args=(VARIANT_DEFCONFIG="$DEFCONFIG")
# The vendor build also merges selinux_defconfig.  Without SELinux the
# LineageOS ramdisk hangs at the Samsung logo.
if [[ -f "$SRC/arch/arm/configs/selinux_defconfig" ]]; then
    defconfig_args+=(SELINUX_DEFCONFIG=selinux_defconfig)
fi
make -C "$SRC" O="$OUT" "${MAKE_ARGS[@]}" "${defconfig_args[@]}" "$BASE_DEFCONFIG"

# Platform and security requirements without which the image will not boot
# or will lose the features this kernel exists for.
require_config CONFIG_SEC_GT58_PROJECT=y
require_config CONFIG_MACH_GT58_CAN_BMC=y
require_config CONFIG_ANDROID_LOW_MEMORY_KILLER_AUTODETECT_OOM_ADJ_VALUES=y
require_config CONFIG_SECURITY_SELINUX=y
require_config CONFIG_KSU=y
require_config CONFIG_KSU_MANUAL_HOOK=y
require_config CONFIG_CPU_FREQ_DEFAULT_GOV_LIONFISH=y
require_config CONFIG_OVERLAYFS_FS=y
require_config CONFIG_TMPFS_XATTR=y
forbid_config CONFIG_KALLSYMS_ALL=y
forbid_config CONFIG_DEBUG_PREEMPT=y
forbid_config CONFIG_SCHED_DEBUG=y
ok ".config generated and checked"

# --- compile -----------------------------------------------------------------
info "Compiling kernel and DTBs"
# 3.10's mkcompile_h keeps the old compile.h when only the date changes, so a
# rebuilt kernel would keep advertising the first build's timestamp.
rm -f "$OUT/include/generated/compile.h"
make -C "$SRC" O="$OUT" -j"$JOBS" "${MAKE_ARGS[@]}" zImage dtbs

ZIMAGE="$OUT/arch/arm/boot/zImage"
IMAGE="$OUT/arch/arm/boot/Image"
[[ -s "$ZIMAGE" ]] || die "missing $ZIMAGE"
[[ -s "$IMAGE" ]] || die "missing $IMAGE"
dtb_count=$(find "$OUT/arch/arm/boot/dts" -maxdepth 1 -name '*.dtb' -print0 | tr -d '\0' | wc -c)
[[ $dtb_count -gt 0 ]] || die "no DTBs were built"
ok "zImage, Image and DTBs built"

# --- QCDT image --------------------------------------------------------------
# This Samsung/Qualcomm boot image stores a QCDT container in the dt section,
# not a single raw DTB; dtbTool combines the built DTBs with their chipset
# ids.  The trailing slash on the input directory is required, otherwise the
# scan silently finds 0 DTBs.
info "Packing QCDT image"
DTIMAGE="$OUT/dt.img"
"$SRC/tools/dtbTool" -o "$DTIMAGE" -s "$PAGE_SIZE" \
    -p "$OUT/scripts/dtc/" "$OUT/arch/arm/boot/dts/"
[[ -s "$DTIMAGE" ]] || die "dtbTool produced no output"
[[ "$(head -c 4 "$DTIMAGE")" == "QCDT" ]] \
    || die "dtbTool output is not a QCDT container"
ok "QCDT image built"

# --- full boot image ---------------------------------------------------------
KERNEL_RELEASE="$(make -s -C "$SRC" O="$OUT" ARCH=arm \
    CROSS_COMPILE="$TC/bin/$CROSS" kernelrelease | tail -n1)"
[[ -n "$KERNEL_RELEASE" ]] || die "could not determine kernelrelease"

# The kernel's own release string carries the localversion suffix
# (CONFIG_LOCALVERSION="-TabKernel"), so it reads 3.10.108-TabKernel.  That
# suffix is part of `uname -a` and stays in the kernel, but it would repeat
# the project name in the file name and the release tag - "TabKernel" twice
# in a row.  Strip it for naming: TabKernel-3.10.108-<stamp>-boot.img.
LOCALVERSION="$(sed -n 's/^CONFIG_LOCALVERSION="\(.*\)"$/\1/p' "$OUT/.config")"
KERNEL_VERSION="$KERNEL_RELEASE"
if [[ -n "$LOCALVERSION" && "$KERNEL_RELEASE" == *"$LOCALVERSION" ]]; then
    KERNEL_VERSION="${KERNEL_RELEASE%"$LOCALVERSION"}"
fi
[[ -n "$KERNEL_VERSION" ]] || KERNEL_VERSION="$KERNEL_RELEASE"

BOOTIMG="$OUT/$KERNEL_NAME-$KERNEL_VERSION-$BUILD_STAMP-boot.img"
info "Building boot image"
python3 "$MAKE_BOOTIMG" "$REFERENCE_BOOT" "$ZIMAGE" "$DTIMAGE" "$BOOTIMG" \
    "$BOOT_CMDLINE_EXTRA"
[[ -s "$BOOTIMG" ]] || die "boot image was not created"
ok "$(basename "$BOOTIMG")"

( cd "$OUT" && sha256sum "$(basename "$BOOTIMG")" > SHA256SUMS )
SHA256="$(awk '{print $1}' "$OUT/SHA256SUMS")"

# --- release metadata --------------------------------------------------------
cp -f "$OUT/.config" "$OUT/kernel.config"

# The patched vendor script ships with every release: flashing boot does not
# touch /vendor, but a ROM reinstall needs this patch for lionfish to stay the
# default governor after boot_completed.
mkdir -p "$OUT/vendor"
install -m 644 "$VENDOR_DIR/init.qcom.post_boot.sh" \
    "$OUT/vendor/init.qcom.post_boot.sh"
install -m 755 "$VENDOR_DIR/apply-vendor-patch.sh" \
    "$OUT/vendor/apply-vendor-patch.sh"
VENDOR_MD5="$(md5sum "$OUT/vendor/init.qcom.post_boot.sh" | awk '{print $1}')"
[[ "$VENDOR_MD5" == "954223ee2a73bbbe03b8ef8bec3e55a5" ]] \
    || die "patched vendor script has unexpected md5: $VENDOR_MD5"

BUILD_DATE="$(date -u '+%Y-%m-%d %H:%M:%S')"
sed \
    -e "s|@KERNEL_RELEASE@|$KERNEL_VERSION|g" \
    -e "s|@BOOTIMG_NAME@|$(basename "$BOOTIMG")|g" \
    -e "s|@SHA256@|$SHA256|g" \
    -e "s|@KERNEL_COMMIT@|$KERNEL_COMMIT|g" \
    -e "s|@TOOLCHAIN_VERSION@|$TOOLCHAIN_VERSION|g" \
    -e "s|@BUILD_DATE@|$BUILD_DATE|g" \
    "$RELEASE_TEMPLATE" > "$OUT/release-body.md"
if grep -qE '@[A-Z_]+@' "$OUT/release-body.md"; then
    die "release-body.md still contains placeholders"
fi

BUILD_SECONDS="$(( $(date +%s) - START ))"
{
    printf 'kernel_version=%s\n' "$KERNEL_VERSION"
    printf 'kernel_release=%s\n' "$KERNEL_RELEASE"
    printf 'build_stamp=%s\n' "$BUILD_STAMP"
    printf 'boot_image=%s\n' "$(basename "$BOOTIMG")"
    printf 'sha256=%s\n' "$SHA256"
    printf 'kernel_commit=%s\n' "$KERNEL_COMMIT"
    printf 'toolchain=%s\n' "$TOOLCHAIN_VERSION"
    printf 'build_seconds=%s\n' "$BUILD_SECONDS"
    printf 'tag=%s\n' "$KERNEL_NAME-$KERNEL_VERSION-$BUILD_STAMP"
} > "$OUT/build-info.txt"

printf '\n==> Done\n'
cat "$OUT/build-info.txt"
