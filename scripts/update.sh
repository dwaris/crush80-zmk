#!/bin/bash
# Crush80 ZMK Firmware Update Script
# Usage: bash update.sh [--build] [--firmware PATH] [--port PATH]
#
# Flashes ZMK firmware onto a running Crush80 keyboard via rainy75_dfu.py
# (pure-Python mcumgr SMP client over USB CDC ACM, no external mcumgr binary).
# The keyboard must already be running ZMK (with MCUmgr support).
#
# Firmware location (checked in order):
#   1. --firmware PATH argument
#   2. CRUSH80_FIRMWARE environment variable
#   3. dist/crush80-zmk-app.signed.bin (default)
#
# Port selection (checked in order):
#   1. --port PATH argument
#   2. CRUSH80_PORT (or RAINY75_PORT) environment variable
#   3. Auto-detected Crush 80 console interface (interface 0)
#
# What this does:
#   1. (optional) Rebuilds firmware if --build is passed
#   2. Detects the Crush 80 console serial port (interface 0)
#   3. Uploads firmware to slot 1 and verifies its hash
#   4. Marks for test boot and resets the keyboard
#   5. Auto-confirm happens on next boot (mcuboot_confirm.c)

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
FIRMWARE="${CRUSH80_FIRMWARE:-$REPO_DIR/dist/crush80-zmk-app.signed.bin}"
PORT="${CRUSH80_PORT:-${RAINY75_PORT:-}}"
DO_BUILD=false

while [[ $# -gt 0 ]]; do
    case "$1" in
        --build)
            DO_BUILD=true
            shift
            ;;
        --firmware)
            if [[ $# -lt 2 ]]; then
                echo "ERROR: --firmware requires a PATH argument."
                exit 1
            fi
            FIRMWARE="$2"
            shift 2
            ;;
        --firmware=*)
            FIRMWARE="${1#--firmware=}"
            shift
            ;;
        --port)
            if [[ $# -lt 2 ]]; then
                echo "ERROR: --port requires a PATH argument."
                exit 1
            fi
            PORT="$2"
            shift 2
            ;;
        --port=*)
            PORT="${1#--port=}"
            shift
            ;;
        --help|-h)
            echo "Usage: bash update.sh [--build] [--firmware PATH] [--port PATH]"
            echo ""
            echo "  --build           Rebuild firmware before flashing"
            echo "  --firmware PATH   Path to .signed.bin file"
            echo "  --port PATH       Serial port device (default: auto-detect Crush 80 iface 0)"
            echo ""
            echo "Environment variables:"
            echo "  CRUSH80_FIRMWARE  Path to firmware .signed.bin (alternative to --firmware)"
            echo "  CRUSH80_PORT      Serial port device (alternative to --port)"
            echo "  CRUSH80_KEYMAP    Path to .keymap file (used by --build)"
            echo ""
            echo "After flashing, wait ~12s or UNPLUG and REPLUG the keyboard for MCUboot swap."
            exit 0
            ;;
        *)
            echo "ERROR: Unknown option: $1"
            echo "Run with --help for usage."
            exit 1
            ;;
    esac
done

# Optional rebuild
if [ "$DO_BUILD" = true ]; then
    echo "Building firmware..."
    bash "$REPO_DIR/scripts/build.sh" --skip-bridge
    echo ""
fi

# Check firmware exists
if [ ! -f "$FIRMWARE" ]; then
    echo "ERROR: Firmware not found at $FIRMWARE"
    echo "       Run 'nix run .#build' or 'bash scripts/build.sh' first."
    exit 1
fi

echo "=== Crush80 ZMK Firmware Update ==="
echo ""
echo "Firmware: $FIRMWARE ($(wc -c < "$FIRMWARE" | tr -d ' ') bytes)"
echo ""

# Detect serial port (wait up to 15 seconds)
echo "Looking for keyboard serial port..."
echo "  (Make sure the keyboard is plugged in via USB)"
echo ""

SERIAL_PORT=""
WAIT_SECS=15

if [ -n "$PORT" ]; then
    SERIAL_PORT="$PORT"
else
    for i in $(seq 1 $WAIT_SECS); do
        SERIAL_PORT=$(python3 -c "import sys; sys.path.insert(0, '$REPO_DIR/scripts'); import rainy75_rgb; print(rainy75_rgb.find_port() or '')" 2>/dev/null || true)

        if [ -n "$SERIAL_PORT" ]; then
            break
        fi

        printf "\r  Waiting... %d/%ds" "$i" "$WAIT_SECS"
        sleep 1
    done
    echo ""
fi

if [ -z "$SERIAL_PORT" ]; then
    echo "ERROR: No Crush 80 serial device found after ${WAIT_SECS}s."
    echo "       Check USB connection or pass --port /dev/ttyACMx explicitly."
    exit 1
fi

echo "Port:     $SERIAL_PORT"
echo ""

# Ensure serial port is accessible
if [ ! -w "$SERIAL_PORT" ]; then
    echo "Fixing permissions on $SERIAL_PORT..."
    sudo chmod 666 "$SERIAL_PORT" 2>/dev/null || true
fi

# Flash firmware via pure-Python SMP client (verifies slot 1 hash, marks test, resets)
python3 "$REPO_DIR/scripts/rainy75_dfu.py" --port "$SERIAL_PORT" upload "$FIRMWARE" --test --reset
echo ""

echo "=== Upload complete! ==="
echo ""
echo "  If the keyboard reboots automatically into the new slot, wait ~12s for MCUboot swap."
echo "  If not, unplug the USB cable for 2 seconds and plug it back in."
echo "  The firmware auto-confirms after successful boot."
echo ""
echo "  If something goes wrong, unplug/replug again -- MCUboot reverts automatically"
echo "  if the new firmware fails to confirm within 11 seconds."
