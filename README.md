# TabKernel build repository

Automated builds of the **TabKernel** boot image for the Samsung Galaxy
Tab A 8.0 LTE (**SM-T357W**, `gt58ltebmc`, MSM8916, Linux 3.10.108,
ARM32 non-LPAE).

The kernel source lives in
[`TheGreatestTech/MSM8916-Kernel-3.10`](https://github.com/TheGreatestTech/MSM8916-Kernel-3.10)
(`lineage-18.1` branch, BakaSU submodule included). This repository only
carries the build script, the pinned toolchain recipe, the stock boot image
used as a layout/ramdisk reference, and the vendor post-boot patch. The
workflow checks the kernel out into `source/` at build time, so the kernel
tree stays free of CI assets.

BakaSU comes from the upstream [`Baka-SU/BakaSU`](https://github.com/Baka-SU/BakaSU)
repository as a git submodule of the kernel repo.

## What a run produces

Every successful run publishes a GitHub release tagged
`TabKernel-<version>-<UTC stamp>` with:

- `TabKernel-*-boot.img` — full boot image, flashed in TWRP with
  **Install → Install Image → Boot** (not Odin, not an AnyKernel3 zip)
- `SHA256SUMS`
- `build.log`
- `init.qcom.post_boot.sh` + `apply-vendor-patch.sh` — vendor patch bundle

The workflow artifact additionally contains `zImage`, `Image`, `dt.img`,
`kernel.config`, `build-info.txt`, and `release-body.md`.

The kernel's own release string is `3.10.108-TabKernel` — that is what
`uname -a` reports and it stays that way. The `-TabKernel` suffix is stripped
from the file name and the release tag so the project name does not appear
twice in a row.

## Triggering

- **Push to `main`** — builds the tip of `lineage-18.1`.
- **Actions → Build TabKernel → Run workflow** —
  - `kernel_ref`: optional branch, tag or commit of the kernel repository
    (empty = `lineage-18.1` tip)
  - `publish_release`: untick for a test build that only uploads the
    artifact

The build uses Hyper-Linaro `arm-eabi-4.9` (4.9.3, pinned by commit) and
verifies the `arm-eabi-gcc` binary against a SHA-256 before compiling.

## Vendor script

The kernel defaults to the `lionfish` governor, but LineageOS's
`/vendor/bin/init.qcom.post_boot.sh` writes `interactive` at
`sys.boot_completed`. The release carries the patched script (only the
`soc_id 206` governor write and its dead `interactive` tunables removed) and
an adb installer:

```bash
chmod +x apply-vendor-patch.sh
./apply-vendor-patch.sh
```

Flashing a boot image does not touch `/vendor`, so the patch survives kernel
updates. It only has to be reapplied after a ROM reinstall. Expected md5 of
the installed script: `954223ee2a73bbbe03b8ef8bec3e55a5`.

## Local build

```bash
# dependencies (Debian/Ubuntu)
sudo apt install bc bison build-essential cpio flex lib32stdc++6 lib32z1 \
  libc6-i386 libncurses-dev libssl-dev python3 xz-utils

# kernel source + BakaSU submodule
git clone -b lineage-18.1 \
  https://github.com/TheGreatestTech/MSM8916-Kernel-3.10.git source
git -C source submodule update --init --recursive

# pinned toolchain
mkdir -p toolchains
curl -fL -o /tmp/linaro.tar.gz \
  https://github.com/curbthepain/linaro-arm-eabi-4.9/archive/294883e8f8d79fc1a875495aa7e7916eca477952.tar.gz
tar xzf /tmp/linaro.tar.gz -C toolchains
mv toolchains/linaro-arm-eabi-4.9-* toolchains/linaro-arm-eabi-4.9

# build
./scripts/build-kernel.sh
```

Outputs land in `out/`. `source/`, `out/`, and `toolchains/` are ignored by
git. Override `SRC`, `OUT`, `TC`, `JOBS`, or `BUILD_STAMP` via the
environment if needed.

## Layout

```
.github/workflows/build-kernel.yml   CI: checkout, build, artifact, release
scripts/build-kernel.sh              build + package (also runs locally)
scripts/make_bootimg.py              boot.img repacker (reference layout)
reference/boot.img                   stock SM-T357W boot image (layout template)
vendor/                              patched vendor script + adb installer
release-body.md                      release notes template
```
