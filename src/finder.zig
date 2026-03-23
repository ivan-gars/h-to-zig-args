const std = @import("std");
const utils = @import("utils.zig");
const types = @import("types_global.zig");

// Looking to encompass fn name and all potential mentions of the args
pub fn find_fn_bounds(search_buf: []const u8, start: usize) ?types.Bounds {
    const SEARCH_TERM_START = "fn ";
    const SEARCH_TERM_HOME = "arg_";
    const SEARCH_TERM_END = "}";

    const index_home = std.mem.indexOf(
        u8,
        search_buf[start..],
        SEARCH_TERM_HOME,
    ) orelse return null;
    // std.debug.print("HIT: {d} ======\n", .{index_home});
    const index_start = std.mem.lastIndexOf(
        u8,
        search_buf[start .. start + index_home],
        SEARCH_TERM_START,
    ) orelse return null;
    // std.debug.print("HIT: {d} ======\n", .{index_start});
    const index_end_local = std.mem.indexOf(
        u8,
        search_buf[start + index_start ..],
        SEARCH_TERM_END,
    ) orelse return null;
    // std.debug.print("HIT: {d} ======\n", .{index_end_local});

    return .{
        .start = start + index_start + SEARCH_TERM_START.len,
        .end = start + index_start + index_end_local,
    };
}

pub fn get_fn_name(bounded_buf: []const u8) ?[]const u8 {
    const index_end = std.mem.indexOf(
        u8,
        bounded_buf,
        "(",
    ) orelse return null;
    return bounded_buf[0..index_end];
}

pub fn get_nameless_argument(search_buf: []const u8, bounds: types.Bounds) ?types.Bounds {
    const SEARCH_TERM_ARG = "arg_";
    const bounded_buf = search_buf[bounds.start..bounds.end];

    const index_start = std.mem.indexOf(
        u8,
        bounded_buf,
        SEARCH_TERM_ARG,
    ) orelse return null;

    var index_end: usize = 1;
    while (true) {
        if (index_start + index_end > bounded_buf.len) {
            std.debug.print("[WARN] Weird arg_ in {s}\n\n", .{bounded_buf});
            @panic("[PANIC] arg_ argument is cut off at buffer!");
        }
        if (utils.isSeparator(bounded_buf[index_start + index_end])) {
            if (index_end <= 1) {
                std.debug.print("[WARN] Weird arg_ in {s}\n\n", .{bounded_buf});
                @panic("[PANIC] arg_ argument end does not conform to expectations!");
            }
            break;
        }
        index_end += 1;
    }
    index_end += index_start;

    const arg: types.Bounds = .{
        .start = bounds.start + index_start,
        .end = bounds.start + index_end,
    };
    return arg;
}
