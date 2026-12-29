#!/usr/bin/env bash
set -euo pipefail

INSTALL_DIR="${HOME}/.local/share/mprime"
BIN_LINK="${HOME}/.local/bin/mprime"
# Official GIMPS Linux 64-bit release (adjust version URL if needed)
MPRIME_URL="https://www.mersenne.org/download/software/v30/30.19/p95v3019b20.linux64.tar.gz"
TMP_ARCHIVE="/tmp/mprime.tar.gz"

echo "Installing mprime (Prime95 for Linux) to ${INSTALL_DIR}..."

# Ensure curl/wget and tar exist
if ! command -v tar >/dev/null 2>&1; then
    echo "Error: 'tar' is required. Install it with: sudo apt install tar"
    exit 1
fi

mkdir -p "$INSTALL_DIR" "$(dirname "$BIN_LINK")"

if command -v curl >/dev/null 2>&1; then
    curl -fL "$MPRIME_URL" -o "$TMP_ARCHIVE"
elif command -v wget >/dev/null 2>&1; then
    wget -O "$TMP_ARCHIVE" "$MPRIME_URL"
else
    echo "Error: Neither 'curl' nor 'wget' is installed. Install one with: sudo apt install curl"
    exit 1
fi

tar -xzf "$TMP_ARCHIVE" -C "$INSTALL_DIR"
rm -f "$TMP_ARCHIVE"

chmod +x "${INSTALL_DIR}/mprime"
ln -sf "${INSTALL_DIR}/mprime" "$BIN_LINK"

# Pre-configure prime.txt for headless Small FFT torture testing (maximum heat)
cat > "${INSTALL_DIR}/prime.txt" <<'EOF'
V24OptionsConverted=1
WGUID_version=2
TortureTest=1
TortureMem=64
TortureTime=5
MinTortureFFT=4
MaxTortureFFT=32
TortureThreads=0
EOF

# Note: TortureThreads=0 tells mprime to auto-detect all logical CPU threads.
# Ensure local.txt exists to skip the initial GIMPS account prompt
cat > "${INSTALL_DIR}/local.txt" <<'EOF'
UsePrimenet=0
EOF

echo "--------------------------------------------------"
echo "mprime installed successfully!"
echo "Binary location: ${INSTALL_DIR}/mprime"
echo "Symlink created: ${BIN_LINK}"
echo "Pre-configured for Small FFTs (4K-32K, all threads)."
echo ""
echo "If 'mprime' is not found, make sure ~/.local/bin is in your PATH:"
echo "  export PATH=\"\$HOME/.local/bin:\$PATH\""
