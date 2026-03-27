const std = @import("std");
const utils = @import("utils.zig");
const types = @import("types_global.zig");
const alloc_main = @import("main_allocator.zig");

// Looking to encompass fn name and all potential mentions of the args
// OUT =======================================================================
pub fn find_fn_bounds(search_buf: []const u8, start: usize) ?types.Bounds {
    const SEARCH_TERM_START = "fn ";
    const SEARCH_TERM_HOME = "(arg_";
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

// DUMP ======================================================================
pub fn find_desc_bounds(search_buf: []const u8, fn_name: []const u8) ?types.Bounds {
    const HOMING_STR = "name\":";
    const BLK_START: u8 = '{';
    const BLK_END: u8 = '}';
    var temp_arena = alloc_main.temporary();
    defer temp_arena.deinit();

    const quoted_name = std.fmt.allocPrint(
        temp_arena.arena.allocator(),
        "\"{s}\"",
        .{fn_name},
    ) catch {
        std.debug.print("ALLOCATION FAILED ON temp_arena\n", .{});
        return null;
    };

    const index_pref = std.mem.indexOf(u8, search_buf, quoted_name) orelse return null;
    const index_home = std.mem.lastIndexOf(
        u8,
        search_buf[0..index_pref],
        HOMING_STR,
    ) orelse return null;
    const index_start = std.mem.lastIndexOfScalar(
        u8,
        search_buf[0..index_home],
        BLK_START,
    ) orelse return null;
    var index_end: usize = 0;

    {
        var opened_brackets: usize = 1;
        var index: usize = index_home + HOMING_STR.len;
        while (opened_brackets > 0) {
            index += 1;
            if (search_buf[index] == BLK_START) {
                opened_brackets += 1;
            }
            if (search_buf[index] == BLK_END) {
                opened_brackets -= 1;
            }
            if (index - index_start > 10_000) {
                std.debug.print(
                    "Block bounds suspiciously large: [{s}]\n",
                    .{search_buf[index_start..index]},
                );
                return null;
            }
        }
        index_end = index + 1;
    }

    const bounds: types.Bounds = .{ .start = index_start, .end = index_end };
    return bounds;
}

pub fn find_params_bounds(fn_desc_buf: []const u8) ?types.Bounds {
    const HOMING_STR = "\"params\": [";
    const BLK_END: u8 = ']';

    const index_pre = std.mem.indexOf(u8, fn_desc_buf, HOMING_STR) orelse return null;
    const index_start: usize = index_pre + HOMING_STR.len;
    const index_end_pre = std.mem.indexOfScalar(u8, fn_desc_buf[index_start..], BLK_END) orelse return null;
    const index_end: usize = index_end_pre + index_start;

    const bounds: types.Bounds = .{
        .start = index_start,
        .end = index_end,
    };
    return bounds;
}

pub fn get_named_argument(search_buf: []const u8, bounds: types.Bounds) ?types.Bounds {
    const HOMING_STR = "\"name\": \"";
    const bounded_buf = search_buf[bounds.start..bounds.end];

    const index_pre = std.mem.indexOf(
        u8,
        bounded_buf,
        HOMING_STR,
    ) orelse return null;
    const index_start: usize = index_pre + HOMING_STR.len + bounds.start;

    var index_end: usize = 0;
    while (true) {
        if (index_start + index_end > search_buf.len) {
            std.debug.print(
                "[WARN] Weird arg in {s}\n ",
                .{
                    search_buf[bounds.start..bounds.end],
                },
            );
            std.debug.print("start:{d}, end:{d}, pre:{d}\n\n", .{
                index_start,
                index_end,
                index_pre,
            });
            @panic("[PANIC] header dump argument is cut off at buffer!");
        }
        if (utils.isSeparator(search_buf[index_start + index_end])) {
            if (index_end < 1) {
                std.debug.print("[WARN] Weird arg_ in {s}\n\n", .{
                    search_buf[bounds.start..bounds.end],
                });
                std.debug.print("start:{d}, end:{d}, pre:{d}\n\n", .{
                    index_start,
                    index_end,
                    index_pre,
                });
                @panic("[PANIC] arg_ argument end does not conform to expectations!");
            }
            break;
        }
        index_end += 1;
    }
    index_end += index_start;

    const bounds_out: types.Bounds = .{
        .start = index_start,
        .end = index_end,
    };
    return bounds_out;
}
