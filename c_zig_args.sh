#!/usr/bin/env bash
set -euo pipefail

if [ "$#" -lt 2 ]; then
    echo "Usage: $0 <header_file> <zig_file>"
    exit 1
fi

HEADER_FILE=$1
ZIG_FILE=$2
CLANG_VERSION=$(clang -dumpversion)

TMP_JSON="tmp.json"
TMP_REPLACEMENT="tmp_replacement.zig"
trap 'rm -f "$TMP_JSON" "$TMP_REPLACEMENT"' EXIT

zig translate-c "$HEADER_FILE" -I/usr/include \
    -I/usr/lib/clang/$CLANG_VERSION/include >"$ZIG_FILE"

./header_dump_cpp/build/fn_dump "$HEADER_FILE" "$TMP_JSON"

zig build run -- --output "$ZIG_FILE"

cp "$ZIG_FILE" "$ZIG_FILE.old"

if [ ! -f "$TMP_REPLACEMENT" ]; then
    echo "Replacement file not generated"
    exit 1
fi

mv "$TMP_REPLACEMENT" "$ZIG_FILE"
