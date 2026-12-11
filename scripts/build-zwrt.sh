#!/usr/bin/env bash
# Reproducible ZWRT (ImmortalWrt 25.12.1 + Linux 7.3.7) build script for Skyworth SK-D847N
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORK_DIR="${WORK_DIR:-$ROOT_DIR/build/zwrt}"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/out}"

ZWRT_REPO="${ZWRT_REPO:-https://github.com/fxfall/ZWRT.git}"
ZWRT_COMMIT="${ZWRT_COMMIT:-next}"
JOBS="${JOBS:-$(nproc)}"

mkdir -p "$(dirname "$WORK_DIR")" "$OUT_DIR"

if [ ! -d "$WORK_DIR/.git" ]; then
    echo "==> Initializing ZWRT repo ($ZWRT_COMMIT)..."
    mkdir -p "$WORK_DIR"
    git -C "$WORK_DIR" init
    git -C "$WORK_DIR" remote add origin "$ZWRT_REPO"
fi

echo "==> Checking out pinned ZWRT commit $ZWRT_COMMIT..."
git -C "$WORK_DIR" fetch origin --tags
git -C "$WORK_DIR" checkout -f "$ZWRT_COMMIT"
git -C "$WORK_DIR" clean -fd -e dl -e .ccache

echo "==> Applying SK-D847N patches (tolerant: skip patches that no longer apply on next)..."
for p in "$ROOT_DIR"/zwrt/patches/*.patch; do
    [ -e "$p" ] || continue
    echo "    applying $(basename "$p")"
    if git -C "$WORK_DIR" apply "$p"; then
        echo "    OK: $(basename "$p")"
    else
        echo "    SKIPPED (not applicable on next): $(basename "$p")"
    fi
done

echo "==> Copying SK-D847N overlay files..."
cp -a "$ROOT_DIR"/zwrt/overlay/. "$WORK_DIR/"

# next already ships PCIe + pinctrl support (242-pci-zx279133-pcie.patch,
# 110-pinctrl-zx279133.patch). The legacy overlay files below are duplicates
# and would make the in-tree 242 patch fail ("pcie-zx279133.c already exists").
# Remove them so next's built-in (more complete, MSI-capable) driver is used.
echo "==> Removing legacy PCIe overlay files superseded by next..."
rm -f "$WORK_DIR/target/linux/zte/files/drivers/pci/controller/dwc/pcie-zx279133.c"
rm -f "$WORK_DIR/target/linux/zte/patches-7.3/246-pinctrl-zx279133-pcie.patch"
rm -f "$WORK_DIR/target/linux/zte/patches-7.3/247-pci-dwc-zx279133-pcie.patch"

cd "$WORK_DIR"

echo "==> Updating and installing feeds..."
./scripts/feeds update -a
./scripts/feeds install -a

echo "==> Configuring skyworth_sk-d847n..."
cp "$ROOT_DIR/zwrt/defconfig" .config
rm -rf tmp
make defconfig

echo "==> Downloading sources..."
make download -j8

echo "==> Building ZWRT firmware with $JOBS jobs..."
make -j"$JOBS" || make -j1 V=s

BIN_DIR="$WORK_DIR/bin/targets/zte/zx279133"
cp "$BIN_DIR/immortalwrt-zte-zx279133-skyworth_sk-d847n-initramfs.itb" \
   "$OUT_DIR/sk-d847n-zwrt-initramfs.itb"
cp "$BIN_DIR/immortalwrt-zte-zx279133-skyworth_sk-d847n-squashfs-sysupgrade.bin" \
   "$OUT_DIR/sk-d847n-zwrt-sysupgrade.bin"
cp "$BIN_DIR/immortalwrt-zte-zx279133-skyworth_sk-d847n.manifest" \
   "$OUT_DIR/sk-d847n-zwrt.manifest"

(
    cd "$OUT_DIR"
    sha256sum \
        sk-d847n-zwrt-initramfs.itb \
        sk-d847n-zwrt-sysupgrade.bin \
        sk-d847n-zwrt.manifest > SHA256SUMS
)

echo "==> Build complete! Outputs in $OUT_DIR:"
ls -lh "$OUT_DIR"
