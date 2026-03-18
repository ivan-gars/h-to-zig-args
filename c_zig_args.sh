#!/usr/bin/env bash

HEADER_FILE=$1
ZIG_FILE=$2

#/home/arch-ian/Documents/pet_projects/c_zig_header_argument_handler/c_zig_args.sh /home/arch-ian/Documents/pet_projects/zig_gl/.zig-cache/o/807baa85873d298051d5873a3a1fbe48/glad/glad.h src/c_bindings/glad.zig

# FUNC_LINE=$(grep -m1 -E 'arg_[0-9]+' "$ZIG_FILE")
FUNC_LINE_ZIG=$(grep -m1 -E 'arg_9' "$ZIG_FILE")

echo "$FUNC_LINE_ZIG"

FUNC_NAME=$(awk -v var="$FUNC_LINE_ZIG" 'BEGIN {
    if (match(var, /fn[ \t]+[a-zA-Z0-9_]+/))
        print substr(var, RSTART+3, RLENGTH-3)
    }')
echo "$FUNC_NAME"

FUNC_LINE_HEADER=$(grep -m1 -E "$FUNC_NAME" "$HEADER_FILE")
echo "$FUNC_LINE_HEADER"

# awk -v var="$FUNC_LINE" 'BEGIN {
#     while (match(var, /arg_[0-9]+/)) {
#         print substr(var, RSTART, RLENGTH)
#         var = substr(var, RSTART + RLENGTH)
#     }
# }'
ZIG_LINE_ARG_ARR=($(echo "$FUNC_LINE_ZIG" | grep -oE 'arg_[0-9]+'))

for argument in "${ZIG_LINE_ARG_ARR[@]}"; do
    echo "$argument"
done
