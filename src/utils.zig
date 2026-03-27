const std = @import("std");

pub fn isSeparator(c: u8) bool {
    return !std.ascii.isAlphanumeric(c) and c != '_';
}

const zig_forbidden_exact = [_][]const u8{
    // keywords
    "addrspace",
    "align",
    "allowzero",
    "and",
    "anyframe",
    "anytype",
    "asm",
    "break",
    "callconv",
    "catch",
    "comptime",
    "const",
    "continue",
    "defer",
    "else",
    "enum",
    "errdefer",
    "error",
    "export",
    "extern",
    "fn",
    "for",
    "if",
    "inline",
    "linksection",
    "noalias",
    "noinline",
    "nosuspend",
    "opaque",
    "or",
    "orelse",
    "packed",
    "pub",
    "resume",
    "return",
    "struct",
    "suspend",
    "switch",
    "test",
    "threadlocal",
    "try",
    "union",
    "unreachable",
    "usingnamespace",
    "var",
    "volatile",
    "while",

    // primitive / builtin type names and values you do not want to shadow
    "anyopaque",
    "anyerror",
    "bool",
    "c_char",
    "c_short",
    "c_ushort",
    "c_int",
    "c_uint",
    "c_long",
    "c_ulong",
    "c_longlong",
    "c_ulonglong",
    "c_longdouble",
    "comptime_float",
    "comptime_int",
    "f16",
    "f32",
    "f64",
    "f80",
    "f128",
    "false",
    "null",
    "noreturn",
    "true",
    "type",
    "u8",
    "u16",
    "u32",
    "u64",
    "u128",
    "usize",
    "i8",
    "i16",
    "i32",
    "i64",
    "i128",
    "isize",
    "void",
    "undefined",
};

pub fn isForbiddenExact(name: []const u8) bool {
    for (zig_forbidden_exact) |bad| {
        if (std.mem.eql(u8, name, bad)) return true;
    }
    return false;
}

pub fn isArbitraryIntTypeName(name: []const u8) bool {
    // Zig integer type spellings like u1, i7, u65535
    if (name.len < 2) return false;
    if (name[0] != 'u' and name[0] != 'i') return false;

    for (name[1..]) |c| {
        if (c < '0' or c > '9') return false;
    }
    return true;
}

pub fn isBadZigIdentifierName(name: []const u8) bool {
    return isForbiddenExact(name) or isArbitraryIntTypeName(name);
}
