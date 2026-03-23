const std = @import("std");

pub fn isSeparator(c: u8) bool {
    return !std.ascii.isAlphanumeric(c) and c != '_';
}
