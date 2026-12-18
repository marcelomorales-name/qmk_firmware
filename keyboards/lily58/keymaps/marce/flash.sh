#!/usr/bin/env bash
# Compile and flash this keymap, natively on the host (qmk + avr-gcc + avrdude
# come from pacman; no toolbox). The qmk package's udev rules
# (/usr/lib/udev/rules.d/50-qmk.rules) tag the Caterina bootloader device
# `uaccess`, so the logged-in user can write /dev/ttyACM0 without sudo or a group.
set -euo pipefail

KEYBOARD="lily58/rev1"
KEYMAP="marce"
REPO_ROOT="$(git -C "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" rev-parse --show-toplevel)"
HEX_FILE="${REPO_ROOT}/lily58_rev1_marce.hex"
DEVICE="/dev/ttyACM0"
WAIT_TIMEOUT=120 # seconds to wait for the device to appear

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

if [ ! -f "$HEX_FILE" ]; then
    echo "Error: $HEX_FILE not found after compile." >&2
    exit 1
fi

echo "==> Waiting for ${DEVICE} (up to ${WAIT_TIMEOUT}s) -- reset the keyboard into the bootloader now"
echo "    (hold LOWER+RAISE and tap QK_BOOT, or double-tap the reset button)."

max_ticks=$((WAIT_TIMEOUT * 5))
ticks=0
until [ -w "$DEVICE" ]; do
    if [ "$ticks" -ge "$max_ticks" ]; then
        echo "Error: timed out waiting for ${DEVICE} to appear and become writable (is /usr/lib/udev/rules.d/50-qmk.rules installed?)." >&2
        exit 1
    fi
    sleep 0.2
    ticks=$((ticks + 1))
    printf '.'
done
echo
echo "==> Device detected, flashing..."

avrdude -c avr109 -p atmega32u4 -P "$DEVICE" -b 57600 -D -U "flash:w:${HEX_FILE}:i"
