const std = @import("std");

// Looking to encompass fn name and all potential mentions of the args
pub fn find_fn_bounds(search_buf: []const u8, start: usize) ?struct { usize, usize } {
    const SEARCH_TERM_START = "fn ";
    const SEARCH_TERM_HOME = "arg_";
    const SEARCH_TERM_END = "}";

    const index_home = std.mem.indexOf(u8, search_buf[start..], SEARCH_TERM_HOME) orelse return null;
    const index_start = std.mem.lastIndexOf(u8, search_buf[start..index_home], SEARCH_TERM_START) orelse return null;
    const index_end = std.mem.indexOf(u8, search_buf[start + index_start ..], SEARCH_TERM_END) orelse return null;

    return .{ start + index_start + SEARCH_TERM_START.len, start + index_start + index_end };
}

pub fn get_fn_name(bounded_buf: []const u8) ?[]const u8 {
    const index_end = std.mem.indexOf(u8, bounded_buf, "(") orelse return null;
    return bounded_buf[0..index_end];
}
