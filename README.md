# h-to-zig-args

`zig translate-c` does not always preserve C argument names. In some headers, translated Zig wrappers end up with placeholder names such as `arg_1`, `arg_2`, and so on.

This project exists to fix that generically.

## Status

Initial version done, installation and hiccups will be streamlined if demand arises. Issues are welcomed.

## Problem

Example of a translated function with unnamed arguments:

```zig
pub inline fn glSomeFunc(arg_1: GLint, arg_2: GLint, arg_3: GLsizei, arg_4: GLsizei) void {
    return glad_glSomeFunc.?(arg_1, arg_2, arg_3, arg_4);
}
```

What the original header may actually contain:

```c
void glSomeFunc(GLint x, GLint y, GLsizei width, GLsizei height);
```

Desired result after replacement:

```zig
pub inline fn glSomeFunc(x: GLint, y: GLint, width: GLsizei, height: GLsizei) void {
    return glad_glSomeFunc.?(x, y, width, height);
}
```

## Installation and use

### Build fn_dump in header_dump_cpp

`fn_dump` is a small auxiliary C++ tool built with CMake.

#### Requirements

- CMake 3.16 or newer
- C++17-compatible compiler
- LLVM development package
- Clang development package
- Matching LLVM/Clang versions
- Clang CMake targets, either:
  - `clang-cpp`, or
  - split component libraries such as `clangTooling`, `clangFrontend`, `clangAST`, `clangLex`, and `clangBasic`

#### Notes

- `find_package(LLVM REQUIRED CONFIG)` and `find_package(Clang REQUIRED CONFIG)` require installed LLVM/Clang CMake config files.
- On many systems this means installing the `llvm`/`clang` development packages, not just the compiler binaries.
- If CMake cannot find LLVM or Clang automatically, set `LLVM_DIR` and `Clang_DIR` to the directories containing `LLVMConfig.cmake` and `ClangConfig.cmake`.

### Run c_zig_args.sh from project root

```bash
./c_zig_args.sh /path/to/header.h /path/to/translation.zig
```

## Scope

This project focuses on post-processing zig translate-c output. It does not try to replace translate-c, only to improve the result when argument names are lost.

## AI use

The only vibe-coded part of the project is C++ header dump as wrangling API in C++ is not a learning experience I would like to pursue.
As for the rest, AI was used to learn basic Zig concepts, std library, and syntax.
