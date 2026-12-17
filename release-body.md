# TabKernel for Samsung Galaxy Tab A 8.0 LTE (SM-T357W)

LineageOS 18.1 kernel for `gt58ltebmc` — MSM8916, Linux 3.10.108, ARM32
non-LPAE — built with the bare-metal Linaro `arm-eabi-4.9` toolchain.

| | |
|---|---|
| Version | `@KERNEL_RELEASE@` |
| Boot image | `@BOOTIMG_NAME@` |
| SHA-256 | `@SHA256@` |
| Source commit | `@KERNEL_COMMIT@` |
| Toolchain | @TOOLCHAIN_VERSION@ |
| Built | @BUILD_DATE@ UTC |

## Flash

1. Reboot into TWRP.
2. **Install → Install Image →** select `@BOOTIMG_NAME@` **→ Boot**.
3. Reboot to system.

Do not use Odin or an AnyKernel3 zip with this device. The file above is a
complete boot image, not a kernel zip.

## What's included

- **BakaSU** (KernelSU fork) with manual hooks:
  `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`, from the upstream
  `Baka-SU/BakaSU` repository
- **lionfish** as the kernel-default cpufreq governor, including the
  early-boot global-cpufreq-kobject fix
- **Static SELinux symbol exports** — `CONFIG_KALLSYMS_ALL` is *not* set; all
  12 symbols BakaSU's manual hooks need are exported directly and checked at
  build time
- **OverlayFS** with multi-lower support (`lowerdir=a:b`), tmpfs
  `trusted.overlay.*` xattrs, and `/proc/config.gz`
- **Hot-path debug overhead off** — `CONFIG_DEBUG_PREEMPT` and
  `CONFIG_SCHED_DEBUG` are not set

## Vendor script

LineageOS's `/vendor/bin/init.qcom.post_boot.sh` writes `interactive` at
`sys.boot_completed`, which overrides the kernel default. The patched script
removes only that write and the dead `interactive` tunables in the `soc_id 206`
branch — ALMK, core_ctl, HMP, perfd, setprops and restorecon are untouched.

It is attached to this release together with the adb installer:

```bash
# from the directory holding init.qcom.post_boot.sh and apply-vendor-patch.sh
chmod +x apply-vendor-patch.sh
./apply-vendor-patch.sh
```

Flashing a boot image does not touch `/vendor`, so the patch survives kernel
updates. It only has to be reapplied after a ROM reinstall. Expected md5 of
the installed script: `954223ee2a73bbbe03b8ef8bec3e55a5`.

## Verify after boot

```bash
adb shell 'uname -a'
adb shell 'cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor'  # lionfish
adb shell 'grep overlay /proc/filesystems'                             # nodev overlay
adb shell 'su -c id'                                                   # uid=0
```

## Rollback

Flash any earlier `TabKernel-*-boot.img` from a previous release via
TWRP → Install Image → Boot.

`SHA256SUMS` and the full `build.log` are attached to this release.
