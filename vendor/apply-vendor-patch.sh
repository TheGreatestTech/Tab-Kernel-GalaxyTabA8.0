#!/bin/sh
# Push the patched init.qcom.post_boot.sh to a connected device and install it.
# Run from anywhere: ./apply-vendor-patch.sh
set -eu

DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
SRC="$DIR/init.qcom.post_boot.sh"

if [ ! -f "$SRC" ]; then
    echo "missing $SRC" >&2
    exit 1
fi

echo "Pushing $SRC"
adb push "$SRC" /data/local/tmp/init.qcom.post_boot.sh

echo "Installing (remount / rw, copy, restorecon, remount ro)"
adb shell 'mount -o remount,rw / && \
    cp -f /data/local/tmp/init.qcom.post_boot.sh /vendor/bin/init.qcom.post_boot.sh && \
    chmod 755 /vendor/bin/init.qcom.post_boot.sh && \
    restorecon /vendor/bin/init.qcom.post_boot.sh && \
    mount -o remount,ro / && \
    md5sum /vendor/bin/init.qcom.post_boot.sh'

echo
echo "Installed. The patch takes effect on the next boot."
echo "Expected md5: 954223ee2a73bbbe03b8ef8bec3e55a5"
