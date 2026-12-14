# Tab-Kernel for Samsung Galaxy Tab A 8.0 LTE (SM-T357W)

Automated build of the LineageOS 18.1 kernel for `gt58ltebmc`
(MSM8916, Linux 3.10.108, ARM32 non-LPAE).

| | |
|---|---|
| Kernel | `@KERNEL_RELEASE@` |
| Boot image | `@BOOTIMG_NAME@` |
| SHA-256 | `@SHA256@` |
| Source commit | `@KERNEL_COMMIT@` |
| Toolchain | @TOOLCHAIN_VERSION@ |
| Built | @BUILD_DATE@ UTC |

## Flash

TWRP → **Install** → **Install Image** → select the `.img` → **Boot** →
reboot to system.

Do not use Odin or an AnyKernel3 zip with this device.

## Included

- BakaSU (KernelSU fork) with manual hooks:
  `CONFIG_KSU=y`, `CONFIG_KSU_MANUAL_HOOK=y`
- `lionfish` as the kernel-default cpufreq governor, including the early-boot
  global-cpufreq-kobject fix
- static SELinux symbol exports (`CONFIG_KALLSYMS_ALL` is not set) with the
  12-symbol build-time check
- OverlayFS multi-lower support, tmpfs `trusted.overlay.*` xattrs and
  `/proc/config.gz`
- `CONFIG_DEBUG_PREEMPT` and `CONFIG_SCHED_DEBUG` off

## Vendor script

LineageOS's `/vendor/bin/init.qcom.post_boot.sh` writes `interactive` at
`sys.boot_completed`, which overrides the kernel default. The patched script
removes only that write and the dead `interactive` tunables in the `soc_id 206`
branch. It is attached to this release together with the adb installer:

```bash
# from the directory holding init.qcom.post_boot.sh and apply-vendor-patch.sh
chmod +x apply-vendor-patch.sh
./apply-vendor-patch.sh
```

The vendor partition is not touched by a boot image flash, so the patch
persists across kernel updates and only has to be reapplied after a ROM
reinstall. Expected md5 of the installed script:
`954223ee2a73bbbe03b8ef8bec3e55a5`.

## Verify

```bash
adb shell 'uname -a'
adb shell 'cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor'  # lionfish
adb shell 'grep overlay /proc/filesystems'                             # nodev overlay
adb shell 'su -c id'                                                   # uid=0
```

## Rollback

Flash any earlier `Tab-Kernel-*-boot.img` from a previous release via
TWRP → Install Image → Boot.

`SHA256SUMS` and the full `build.log` are attached to this release.
