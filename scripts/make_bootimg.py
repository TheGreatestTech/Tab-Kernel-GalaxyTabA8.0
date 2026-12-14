#!/usr/bin/env python3
"""Build a Samsung/Qualcomm boot.img using a reference boot.img's layout.

Usage: make_bootimg.py <reference-boot.img> <zImage> <dt.img> <output.img>

- Keeps the reference header (addresses, page size, cmdline, os_version).
- Keeps the reference ramdisk bytes exactly.
- Pads our zImage to the reference kernel_size so ramdisk/dt offsets match.
- Computes the AOSP boot image id: sha1(section + LE32(size)) for
  kernel, ramdisk, second (empty), dt.
- Appends SEANDROIDENFORCE as the final 16 bytes.
"""
import hashlib
import struct
import sys

rom_path, zimage_path, dt_path, out_path = sys.argv[1:5]
extra_cmdline = sys.argv[5] if len(sys.argv) > 5 else ""
rom = open(rom_path, "rb").read()
page = struct.unpack("<I", rom[36:40])[0]
ks, ka, rs, ra, ss, sa, tags = struct.unpack("<7I", rom[8:36])
dt_size, os_version = struct.unpack("<2I", rom[40:48])
name = rom[48:64]
cmdline = rom[64:576].split(b"\0")[0]
if extra_cmdline:
    cmdline = (extra_cmdline.strip() + " ").encode() + cmdline
    if len(cmdline) > 512:
        raise SystemExit("cmdline too long for boot image header: %d bytes" % len(cmdline))


def align(x):
    return (x + page - 1) // page * page


ramdisk_off = page + align(ks) + align(ss)
ramdisk = rom[ramdisk_off:ramdisk_off + rs]
dt_off = page + align(ks) + align(rs) + align(ss)
ref_dt = rom[dt_off:dt_off + dt_size]

zimage = open(zimage_path, "rb").read()
dt = open(dt_path, "rb").read()

# Match the reference layout exactly when our kernel is not larger.
if len(zimage) <= ks:
    kernel = zimage + b"\0" * (ks - len(zimage))
else:
    kernel = zimage

sha = hashlib.sha1()
for section in (kernel, ramdisk, b"", dt):
    sha.update(section)
    sha.update(struct.pack("<I", len(section)))
img_id = sha.digest()

hdr = bytearray(1632)
hdr[0:8] = b"ANDROID!"
struct.pack_into("<8I", hdr, 8, len(kernel), ka, len(ramdisk), ra, 0, 0, tags, page)
struct.pack_into("<2I", hdr, 40, len(dt), os_version)
hdr[48:64] = name
hdr[64:64 + len(cmdline)] = cmdline
hdr[576:608] = img_id.ljust(32, b"\0")

out = bytearray()
out += hdr + b"\0" * (align(len(hdr)) - len(hdr))
out += kernel + b"\0" * (align(len(kernel)) - len(kernel))
out += ramdisk + b"\0" * (align(len(ramdisk)) - len(ramdisk))
out += dt + b"\0" * (align(len(dt)) - len(dt))
out += b"SEANDROIDENFORCE"
open(out_path, "wb").write(out)

print(f"wrote {out_path}: {len(out)} bytes, kernel {len(kernel)}, ramdisk {len(ramdisk)}, dt {len(dt)}")
print(f"id {img_id.hex()}")
print(f"ref_dt_size {dt_size}, ref_ramdisk {rs}, page {page}")