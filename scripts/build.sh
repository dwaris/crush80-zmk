#!/bin/bash
# Build all Wobkey Crush 80 ZMK firmware targets.
# Run from repo root: bash build.sh
# Supports macOS and Linux.
#
# Outputs go to dist/ (gitignored):
#   dist/crush80-ota-bridge.bin    ← flash first via flash_ota.py
#   dist/crush80-zmk-app.signed.bin ← flash second via mcumgr
#   dist/crush80-mcuboot.bin       ← only needed for SWS/hardware recovery
#
# Options:
#   bash build.sh --skip-bridge    skip OTA bridge build (faster rebuild)
#   bash build.sh --skip-mcuboot   skip MCUboot build

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SKIP_BRIDGE=false
SKIP_MCUBOOT=true   # MCUboot: built separately or use pre-built copy
                    # Build explicitly with: bash build.sh --build-mcuboot
USE_BLOB=false
USE_PRIVACY=false
USE_TEST_IMAGE=false

for arg in "$@"; do
    case $arg in
        --skip-bridge)    SKIP_BRIDGE=true ;;
        --skip-mcuboot)   SKIP_MCUBOOT=true ;;
        --build-mcuboot)  SKIP_MCUBOOT=false ;;
        --openll)         echo "Note: --openll is a no-op, the open controller is the default." >&2 ;;
        --blob)           USE_BLOB=true ;;
        --privacy)        USE_PRIVACY=true ;;
        --test-image)     USE_TEST_IMAGE=true ;;
    esac
done

# ── Sync keymap config from dotfiles ────────────────────────────────────────
# Priority:
#   1. CRUSH80_KEYMAP env var (explicit path to a .keymap file)
#   2. Dotfiles directory (~/.config/DOTFILES/keybindings/crush80-zmk/)
#   3. Repo default (keymaps/stock.keymap)
DOTFILES_ZMK="${CRUSH80_ZMK_CONFIG:-$HOME/.config/DOTFILES/keybindings/crush80-zmk}"

if [ -n "${CRUSH80_KEYMAP:-}" ] && [ -f "$CRUSH80_KEYMAP" ]; then
    echo "Using keymap from CRUSH80_KEYMAP: $CRUSH80_KEYMAP"
    cp "$CRUSH80_KEYMAP" "$REPO_DIR/zmk/boards/crush80/crush80.keymap"
    # If CRUSH80_APP_CONF is also set, use that
    if [ -n "${CRUSH80_APP_CONF:-}" ] && [ -f "$CRUSH80_APP_CONF" ]; then
        cp "$CRUSH80_APP_CONF" "$REPO_DIR/conf/app.conf"
    fi
elif [ -d "$DOTFILES_ZMK" ]; then
    echo "Syncing config from $DOTFILES_ZMK..."
    [ -f "$DOTFILES_ZMK/crush80.keymap" ] && cp "$DOTFILES_ZMK/crush80.keymap" "$REPO_DIR/zmk/boards/crush80/crush80.keymap"
    [ -f "$DOTFILES_ZMK/app.conf" ] && cp "$DOTFILES_ZMK/app.conf" "$REPO_DIR/conf/app.conf"
elif [ -f "$REPO_DIR/keymaps/stock.keymap" ]; then
    echo "No custom keymap configured — using keymaps/stock.keymap"
    cp "$REPO_DIR/keymaps/stock.keymap" "$REPO_DIR/zmk/boards/crush80/crush80.keymap"
fi

# ── Locate west workspace ────────────────────────────────────────────────────
if [ -f "$REPO_DIR/.workspace_path" ]; then
    # shellcheck source=/dev/null
    source "$REPO_DIR/.workspace_path"
elif [ -d "$REPO_DIR/.workspace/.west" ]; then
    WORKSPACE_DIR="$REPO_DIR/.workspace"
elif [ -d "$REPO_DIR/workspace/.west" ]; then
    WORKSPACE_DIR="$REPO_DIR/workspace"
elif [ -d "$HOME/Projects/crush80-workspace/.west" ]; then
    WORKSPACE_DIR="$HOME/Projects/crush80-workspace"
else
    echo "ERROR: West workspace not found. Run: nix run .#build or bash setup.sh"
    exit 1
fi

export PATH="$HOME/miniforge3/bin:$HOME/.local/bin:$HOME/go/bin:/usr/local/bin:/usr/bin:$PATH"
# West may be installed in Python user site
WEST_USER_BIN="$(python3 -m site --user-base 2>/dev/null || echo "$HOME/.local")/bin"
if [[ -d "$WEST_USER_BIN" ]]; then export PATH="$WEST_USER_BIN:$PATH"; fi

if [ -z "${ZEPHYR_SDK_INSTALL_DIR:-}" ]; then
    NIX_SDK="$(nix build .#zephyrSdk --no-link --print-out-paths 2>/dev/null || true)"
    if [ -n "$NIX_SDK" ] && [ -d "$NIX_SDK" ]; then
        export ZEPHYR_SDK_INSTALL_DIR="$NIX_SDK"
    elif [ -d "$HOME/zephyr-sdk-0.17.0" ]; then
        export ZEPHYR_SDK_INSTALL_DIR="$HOME/zephyr-sdk-0.17.0"
    fi
fi

echo "Workspace: $WORKSPACE_DIR"
echo "Repo:      $REPO_DIR"

export ZEPHYR_BASE="$WORKSPACE_DIR/zephyr"
export Zephyr_DIR="$WORKSPACE_DIR/zephyr/share/zephyr-package/cmake"
export CMAKE_PREFIX_PATH="$WORKSPACE_DIR/zephyr:${CMAKE_PREFIX_PATH:-}"

# ── Sync board files into workspace ──────────────────────────────────────────
echo ""
echo "Syncing board files..."
cp -r "$REPO_DIR/zmk/boards/crush80/"* "$WORKSPACE_DIR/zmk/boards/crush80/"
mkdir -p "$WORKSPACE_DIR/zmk/drivers/led_strip"
cp -r "$REPO_DIR/zmk/drivers/led_strip/"* "$WORKSPACE_DIR/zmk/drivers/led_strip/"
mkdir -p "$WORKSPACE_DIR/zmk/dts/bindings/led-strip"
cp -r "$REPO_DIR/zmk/dts/bindings/led-strip/"* "$WORKSPACE_DIR/zmk/dts/bindings/led-strip/"
rm -rf "$WORKSPACE_DIR/zmk/drivers/led" "$WORKSPACE_DIR/zmk/dts/bindings/led" 2>/dev/null || true

# Sync platform drivers (usb, bluetooth, sensor, watchdog)
for d in usb bluetooth sensor watchdog; do
    rm -rf "$WORKSPACE_DIR/zmk/drivers/$d"
    mkdir -p "$WORKSPACE_DIR/zmk/drivers/$d"
    cp -r "$REPO_DIR/zmk/drivers/$d/"* "$WORKSPACE_DIR/zmk/drivers/$d/"
done

# Sync DTS bindings for platform drivers
for d in usb bluetooth sensor watchdog; do
    rm -rf "$WORKSPACE_DIR/zmk/dts/bindings/$d"
    mkdir -p "$WORKSPACE_DIR/zmk/dts/bindings/$d"
    cp -r "$REPO_DIR/zmk/dts/bindings/$d/"* "$WORKSPACE_DIR/zmk/dts/bindings/$d/"
done
rm -rf "$WORKSPACE_DIR/zmk/dts/bindings/behaviors"
mkdir -p "$WORKSPACE_DIR/zmk/dts/bindings/behaviors"
cp -r "$REPO_DIR/zmk/dts/bindings/behaviors/"* "$WORKSPACE_DIR/zmk/dts/bindings/behaviors/" 2>/dev/null || true
mkdir -p "$WORKSPACE_DIR/zmk/dts"
cp -r "$REPO_DIR/zmk/dts/"*.dtsi "$WORKSPACE_DIR/zmk/dts/" 2>/dev/null || true

# Sync module root files (CMakeLists.txt, Kconfig, module.yml, src/, include/)
cp "$REPO_DIR/zmk/CMakeLists.txt" "$WORKSPACE_DIR/zmk/"
cp "$REPO_DIR/zmk/Kconfig" "$WORKSPACE_DIR/zmk/"
mkdir -p "$WORKSPACE_DIR/zmk/zephyr"
cp "$REPO_DIR/zmk/zephyr/module.yml" "$WORKSPACE_DIR/zmk/zephyr/"
rm -rf "$WORKSPACE_DIR/zmk/src" "$WORKSPACE_DIR/zmk/include"
mkdir -p "$WORKSPACE_DIR/zmk/src" "$WORKSPACE_DIR/zmk/include"
cp -r "$REPO_DIR/zmk/src/"* "$WORKSPACE_DIR/zmk/src/" 2>/dev/null || true
cp -r "$REPO_DIR/zmk/include/"* "$WORKSPACE_DIR/zmk/include/" 2>/dev/null || true

# Sync conf files
mkdir -p "$WORKSPACE_DIR/conf"
cp "$REPO_DIR/conf/"* "$WORKSPACE_DIR/conf/"

echo "  Done."

cd "$WORKSPACE_DIR"

CONF="$REPO_DIR/conf/app.conf"
if [ "$USE_BLOB" = true ]; then
    if [ "$USE_PRIVACY" = true ]; then
        echo "Error: --privacy cannot be combined with --blob (privacy is only tested with the open controller)." >&2
        exit 1
    fi
    CONF="$CONF;$WORKSPACE_DIR/conf/blob.conf"
else
    CONF="$CONF;$WORKSPACE_DIR/conf/openll.conf"
    if [ "$USE_PRIVACY" = true ]; then
        CONF="$CONF;$WORKSPACE_DIR/conf/privacy.conf"
    fi
fi
if [ "$USE_TEST_IMAGE" = true ]; then
    CONF="$CONF;$WORKSPACE_DIR/conf/test-image.conf"
    echo "Note: --test-image: the image will NOT confirm itself (mcumgr image confirm <hash>)." >&2
fi

OVERLAY="$WORKSPACE_DIR/conf/mcumgr.overlay"
APP_OVERLAY="$WORKSPACE_DIR/conf/mcumgr.overlay;$WORKSPACE_DIR/conf/studio-usb.overlay"

# Crush 80 specific overrides:
#   app.conf already sets CONFIG_ZMK_KEYBOARD_NAME but this override
#   ensures the name is correct even if app.conf is not the primary conf.
OVERRIDE_CONF="$(mktemp /tmp/crush80_override_XXXXXX)"
cat > "$OVERRIDE_CONF" << 'EOF'
CONFIG_ZMK_KEYBOARD_NAME="Crush 80"
EOF

# ── MCUboot ──────────────────────────────────────────────────────────────────
if [ "$SKIP_MCUBOOT" = false ]; then
    echo ""
    echo "[1/3] Building MCUboot..."
    west build \
        -s bootloader/mcuboot/boot/zephyr \
        -b crush80 \
        -d build-mcuboot \
        --pristine \
        -- \
        -DEXTRA_CONF_FILE="$WORKSPACE_DIR/conf/mcuboot.conf" \
        -DDTC_OVERLAY_FILE="$WORKSPACE_DIR/conf/mcuboot.overlay" \
        -DBOARD_ROOT="$WORKSPACE_DIR/zmk" \
        -DDTS_ROOT="$WORKSPACE_DIR/zmk"
    echo "  MCUboot: OK"
fi

# ── OTA bridge ───────────────────────────────────────────────────────────────
if [ "$SKIP_BRIDGE" = false ]; then
    echo ""
    echo "[2/3] Building OTA bridge..."
    # Bridge uses only ota-bridge.conf — NOT app.conf (which enables MCUboot)
    BRIDGE_OVERRIDE="$(mktemp /tmp/crush80_bridge_XXXXXX)"
    printf 'CONFIG_ZMK_KEYBOARD_NAME="Crush 80 Bridge"\n' > "$BRIDGE_OVERRIDE"
    west build \
        -s zmk-src/app \
        -b crush80 \
        -d build-bridge \
        --pristine \
        -- \
        -DEXTRA_CONF_FILE="$WORKSPACE_DIR/conf/ota-bridge.conf;$BRIDGE_OVERRIDE" \
        -DDTC_OVERLAY_FILE="$OVERLAY" \
        -DBOARD_ROOT="$WORKSPACE_DIR/zmk" \
        -DDTS_ROOT="$WORKSPACE_DIR/zmk"
    rm -f "$BRIDGE_OVERRIDE"
    echo "  OTA bridge: OK"
fi

# ── ZMK application ──────────────────────────────────────────────────────────
echo ""
echo "[3/3] Building ZMK application..."
west build \
    -s zmk-src/app \
    -b crush80 \
    -d build-crush80 \
    --pristine \
    -- \
    -DEXTRA_CONF_FILE="$CONF;$OVERRIDE_CONF" \
    -DDTC_OVERLAY_FILE="$APP_OVERLAY" \
    -DBOARD_ROOT="$WORKSPACE_DIR/zmk" \
    -DDTS_ROOT="$WORKSPACE_DIR/zmk"
echo "  ZMK app: OK"

rm -f "$OVERRIDE_CONF"

# ── Collect artifacts into dist/ ─────────────────────────────────────────────
echo ""
echo "Collecting artifacts to dist/..."
DIST="$WORKSPACE_DIR/dist"
mkdir -p "$DIST"

if [ "$SKIP_BRIDGE" = false ]; then
    cp "build-bridge/zephyr/zmk.bin" "$DIST/crush80-ota-bridge.bin"
    python3 "$REPO_DIR/scripts/prepare_ota.py" "$DIST/crush80-ota-bridge.bin"
fi
cp     "build-crush80/zephyr/zmk.signed.bin" "$DIST/crush80-zmk-app.signed.bin"
cp     "build-crush80/zephyr/zmk.bin"        "$DIST/crush80-zmk-app.bin"
if [ "$SKIP_MCUBOOT" = false ]; then
    cp "build-mcuboot/zephyr/zephyr.bin" "$DIST/crush80-mcuboot.bin"
elif [ -f "build-mcuboot/zephyr/zephyr.bin" ]; then
    cp "build-mcuboot/zephyr/zephyr.bin" "$DIST/crush80-mcuboot.bin"
fi

# Also copy to repo dist/ for easy Windows access
mkdir -p "$REPO_DIR/dist"
cp "$DIST"/*.bin "$REPO_DIR/dist/" 2>/dev/null || true

echo ""
echo "=============================================="
echo "  Build complete!"
echo ""
echo "  dist/crush80-ota-bridge.bin      ← flash first"
echo "  dist/crush80-zmk-app.signed.bin  ← flash second"
echo ""
echo "  Next: bash flash.sh"
echo "=============================================="
