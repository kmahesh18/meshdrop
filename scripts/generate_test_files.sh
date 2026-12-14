#!/usr/bin/env bash
set -euo pipefail

OUT_DIR="${1:-/tmp/meshdrop_test_files}"
mkdir -p "$OUT_DIR"

echo "Generating non-sensitive test files in $OUT_DIR..."

# Empty file (0 bytes)
: > "$OUT_DIR/empty_file.txt"

# 1 KB text file
python3 -c "print('MeshDrop deterministic test payload line.\n' * 25, end='')" > "$OUT_DIR/sample_1kb.txt"

# Unicode & space filenames
printf 'MeshDrop Unicode & spaces verification payload — café 日本語 🚀\n' > "$OUT_DIR/notes café 日本語 (test).txt"

# Binary test files: 100 KB, 1 MB, 10 MB, 50 MB, 100 MB
dd if=/dev/urandom of="$OUT_DIR/binary_100kb.bin" bs=1024 count=100 status=none
dd if=/dev/urandom of="$OUT_DIR/binary_1mb.bin" bs=1048576 count=1 status=none
dd if=/dev/urandom of="$OUT_DIR/binary_10mb.bin" bs=1048576 count=10 status=none
dd if=/dev/urandom of="$OUT_DIR/binary_50mb.bin" bs=1048576 count=50 status=none
dd if=/dev/urandom of="$OUT_DIR/binary_100mb.bin" bs=1048576 count=100 status=none

echo "Generated files and SHA-256 checksums:"
sha256sum "$OUT_DIR"/* | tee "$OUT_DIR/SHA256SUMS.txt"
