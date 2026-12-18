#!/usr/bin/env bash
# Compile and flash this keymap, natively on the host (qmk + arm-none-eabi-gcc
# come from pacman; no toolbox). This is RP2040: putting it in bootloader mode
# makes it mount as a plain USB mass-storage drive (RPI-RP2) and "flashing" is
# just copying the .uf2 onto it -- no avrdude, no serial device permissions.
set -euo pipefail

KEYBOARD="crkbd/rev4_1/standard"
KEYMAP="marce"
REPO_ROOT="$(git -C "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" rev-parse --show-toplevel)"
UF2_FILE="${REPO_ROOT}/crkbd_rev4_1_standard_marce.uf2"
WAIT_TIMEOUT=120 # seconds to wait for the drive to appear

skip_compile=0
for arg in "$@"; do
    case "$arg" in
        --flash-only) skip_compile=1 ;;
        *)
            echo "Usage: $0 [--flash-only]" >&2
            exit 1
            ;;
    esac
done

if [ "$skip_compile" -eq 0 ]; then
    echo "==> Compiling ${KEYBOARD}:${KEYMAP}..."
    (cd "$REPO_ROOT" && qmk compile -kb "$KEYBOARD" -km "$KEYMAP")
fi

if [ ! -f "$UF2_FILE" ]; then
    echo "Error: $UF2_FILE not found after compile." >&2
    exit 1
fi

echo "==> Waiting for the RPI-RP2 drive (up to ${WAIT_TIMEOUT}s) -- put the keyboard in bootloader mode now"
echo "    (hold Q while plugging in the left/master half, or P for the right half)."

max_ticks=$((WAIT_TIMEOUT * 5))
ticks=0
device=""
until [ -n "$device" ]; do
    device=$(lsblk -rno NAME,LABEL | awk '$2 == "RPI-RP2" { print "/dev/" $1; exit }')
    [ -n "$device" ] && break
    if [ "$ticks" -ge "$max_ticks" ]; then
        echo "Error: timed out waiting for the RPI-RP2 drive to appear." >&2
        exit 1
    fi
    sleep 0.2
    ticks=$((ticks + 1))
    printf '.'
done
echo
echo "==> Drive detected at ${device}"

# Mount the drive ourselves via udisks (no root needed). If it is already
# mounted (auto-mounted, or a previous run didn't eject it), reuse that.
existing_mount=$(lsblk -no MOUNTPOINT "$device")
if [ -n "$existing_mount" ]; then
    mount_path="$existing_mount"
else
    udisks_output=$(udisksctl mount -b "$device")
    mount_path=$(printf '%s' "$udisks_output" | sed -n 's/.* at //p')
    if [ -z "$mount_path" ]; then
        echo "Error: could not determine mount path from: $udisks_output" >&2
        exit 1
    fi
fi

echo "==> Mounted at ${mount_path}, flashing..."
cp "$UF2_FILE" "$mount_path/"
echo "==> Done -- the board will flash itself and reboot automatically."
