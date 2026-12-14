# reference/boot.img

Stock SM-T357W (Android 5.1.1) boot image used only as a layout template by
`scripts/make_bootimg.py`:

- header fields (page size, addresses, tags, os_version),
- kernel cmdline,
- ramdisk bytes, kept verbatim,
- the `SEANDROIDENFORCE` footer and AOSP boot id scheme.

The kernel (`zImage`) and QCDT (`dt.img`) sections are replaced on every
build. The file is never flashed as-is.

SHA-256: `8d5767a76a009f1ccc112b33784d22ad11357e3c8b877d2e63fc053d4f621e18`
