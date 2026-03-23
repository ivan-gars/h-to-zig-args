const std = @import("std");
const cz_arg = @import("c_zig_header_argument_handler");
const finder = @import("finder.zig");
const utils = @import("utils.zig");
const types = @import("types_global.zig");

const ARG_PATH_HEADER: []const u8 = "--header";
const ARG_PATH_OUTPUT: []const u8 = "--output";

const MB = 1024 * 1024;

pub fn main() !void {
    // backing buffer
    var base_buffer: [10 * MB]u8 = undefined;

    // arena on top of it
    var fba = std.heap.FixedBufferAllocator.init(&base_buffer);

    const arena_fixed = fba.allocator();

    var args = std.process.args();
    _ = args.next();

    var arg_path_header: []const u8 = "";
    var arg_path_output: []const u8 = "";

    std.debug.print("\n", .{});

    while (args.next()) |argZt| {
        const arg: []const u8 = argZt[0..argZt.len];

        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            std.debug.print("Usage: app [--help|-h] [{s} VALUE]\n", .{ARG_PATH_HEADER});
            return;
        } else if (std.mem.eql(u8, arg, ARG_PATH_HEADER)) {
            if (args.next()) |valueZt| {
                const value: []const u8 = valueZt[0..valueZt.len];

                // std.debug.print("Header path: {s}\n", .{value});
                if (!cz_arg.fileExists(value)) {
                    std.debug.print("Invalid path for {s}\n", .{ARG_PATH_HEADER});
                    return;
                }
                arg_path_header = value;
            } else {
                std.debug.print("Missing value for {s}\n", .{ARG_PATH_HEADER});
                return;
            }
        } else if (std.mem.eql(u8, arg, ARG_PATH_OUTPUT)) {
            if (args.next()) |valueZt| {
                const value: []const u8 = valueZt[0..valueZt.len];

                // std.debug.print("End file path: {s}\n", .{value});
                if (!cz_arg.fileExists(value)) {
                    std.debug.print("Invalid path for {s}\n", .{ARG_PATH_OUTPUT});
                    return;
                }
                arg_path_output = value;
            } else {
                std.debug.print("Missing value for {s}\n", .{ARG_PATH_OUTPUT});
                return;
            }
        }
    }

    const buffer_header = try arena_fixed.alloc(u8, 2 * MB);
    const buffer_output = try arena_fixed.alloc(u8, 2 * MB);
    // const buffer_replacement = try arena_fixed.alloc(u8, 3 * MB);

    const file_header = try std.fs.cwd().openFile(arg_path_header, .{});
    defer file_header.close();
    const file_output = try std.fs.cwd().openFile(arg_path_output, .{});
    defer file_output.close();

    const size_header = try file_header.read(buffer_header);
    const size_output = try file_output.read(buffer_output);
    std.debug.print("Output file size: {d}\nHeader file size: {d}\n", .{ size_output, size_header });

    // FUNCTION NAME SETTER
    const DBG_SEARCH_START = (std.mem.indexOf(u8, buffer_output, " glMapGrid2d") orelse 5) - 5;
    var fn_bounds: types.Bounds = .{
        .start = DBG_SEARCH_START,
        .end = 0,
    };
    const fn_name = try arena_fixed.alloc(u8, 50); //up to 50 char sounds reasonable
    var fn_name_len: usize = 0;

    if (finder.find_fn_bounds(buffer_output, fn_bounds.start)) |value| {
        fn_bounds = value;
        std.debug.print(
            "Function found: {s}\nIn bounds [{d}|{d}]\n\n",
            .{ buffer_output[fn_bounds.start..fn_bounds.end], fn_bounds.start, fn_bounds.end },
        );
    } else {
        std.debug.print("fn_bounds is null\n", .{});
        return;
    }
    if (finder.get_fn_name(buffer_output[fn_bounds.start..fn_bounds.end])) |value| {
        std.mem.copyForwards(u8, fn_name, value);
        fn_name_len = value.len;
        std.debug.print(
            "Function name: [{s}]\n\n",
            .{fn_name[0..fn_name_len]},
        );
    } else {
        std.debug.print("fn_name is null\n", .{});
        return;
    }

    // ARG ARRAY CREATOR
    const ARGS_COUNT_MAX = 20; //up to 20 arguments sounds reasonable
    const arg_nameless_store = try arena_fixed.alloc(types.Bounds, ARGS_COUNT_MAX);
    var arg_nameless_count: usize = 0;

    {
        var arg_strings: [ARGS_COUNT_MAX][]const u8 = undefined;
        var bounds_inner: types.Bounds = .{
            .start = fn_bounds.start,
            .end = fn_bounds.end,
        };
        while (true) {
            if (finder.get_nameless_argument(buffer_output, bounds_inner)) |value| {
                var is_duplicate = false;
                const str_candidate = buffer_output[value.start..value.end];
                for (arg_strings) |existing| {
                    if (std.mem.eql(u8, existing, str_candidate)) {
                        is_duplicate = true;
                        break;
                    }
                }
                if (!is_duplicate) {
                    arg_strings[arg_nameless_count] = str_candidate;
                    arg_nameless_store[arg_nameless_count] = value;
                    arg_nameless_count += 1;
                }
                bounds_inner.start = value.end;
            } else {
                std.debug.print("Number of args: {d}\n", .{arg_nameless_count});
                break;
            }
        }
    }

    {
        var index: usize = 0;
        while (index < arg_nameless_count) {
            const store = arg_nameless_store[index];
            std.debug.print("Arg {d}: [{s}]\n", .{
                index,
                buffer_output[store.start..store.end],
            });
            index += 1;
        }
    }

    // FUNCTION HEADER ANALYZER

    // Prints to stderr, ignoring potential errors.
    try cz_arg.bufferedPrint();
}
