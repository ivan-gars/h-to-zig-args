const std = @import("std");
const cz_arg = @import("c_zig_header_argument_handler");
const finder = @import("finder.zig");
const utils = @import("utils.zig");
const types = @import("types_global.zig");
const constants = @import("config.zig");
const alloc_main = @import("main_allocator.zig");

const ARG_PATH_HEADER: []const u8 = "--header";
const ARG_PATH_OUTPUT: []const u8 = "--output";
const ARG_PATH_HEADER_DEFAULT = constants.ARG_PATH_HEADER_DEFAULT;

const MB = constants.MB;

pub fn main() !void {
    alloc_main.init();
    const alloc_fixed = alloc_main.allocator();

    var args = std.process.args();
    _ = args.next();

    var arg_path_header: []const u8 = "";
    var arg_path_output: []const u8 = "";

    std.debug.print("\n", .{});

    while (args.next()) |argZt| {
        const arg: []const u8 = argZt[0..argZt.len];

        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            std.debug.print("Usage: app [--help|-h] [{s} PATH_TO_HEADER_DUMP] [{s} PATH_TO_OUTPUT_FILE]\n", .{ ARG_PATH_HEADER, ARG_PATH_OUTPUT });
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
            }
        }
    }
    if (arg_path_header.len == 0) {
        if (!cz_arg.fileExists(ARG_PATH_HEADER_DEFAULT)) {
            std.debug.print("Missing file {s} or option {s}\n", .{ ARG_PATH_HEADER_DEFAULT, ARG_PATH_HEADER });
            return;
        }
        arg_path_header = ARG_PATH_HEADER_DEFAULT;
    }
    if (arg_path_output.len == 0) {
        std.debug.print("Missing value for {s}\n", .{ARG_PATH_OUTPUT});
        return;
    }

    const buffer_header = try alloc_fixed.alloc(u8, 2 * MB);
    const buffer_output = try alloc_fixed.alloc(u8, 2 * MB);
    const buffer_replacement = try alloc_fixed.alloc(u8, 3 * MB);

    const file_header = try std.fs.cwd().openFile(arg_path_header, .{});
    defer file_header.close();
    const file_output = try std.fs.cwd().openFile(arg_path_output, .{});
    defer file_output.close();

    const size_header = try file_header.read(buffer_header);
    const size_output = try file_output.read(buffer_output);
    std.debug.print("Output file size: {d}\nHeader file size: {d}\n", .{ size_output, size_header });

    // PERSISTENT VARIABLES IN MAIN LOOP
    // fn
    const DBG_SEARCH_START =
        if (constants.DEBUG_TEST)
            if (std.mem.indexOf(
                u8,
                buffer_output,
                constants.DBG_STARTER_FN,
            )) |idx| //arbitrary from GLAD
                idx - 5
            else
                0
        else
            0;
    var fn_bounds: types.Bounds = .{
        .start = DBG_SEARCH_START,
        .end = 0,
    };
    const fn_name = try alloc_fixed.alloc(u8, 50); //up to 50 char sounds reasonable
    var fn_name_len: usize = 0;

    // args
    const ARGS_COUNT_MAX = constants.ARGS_COUNT_MAX;
    const arg_nameless_store = try alloc_fixed.alloc(types.Bounds, ARGS_COUNT_MAX);
    var arg_nameless_count: usize = 0;
    const arg_named_store = try alloc_fixed.alloc(types.Bounds, ARGS_COUNT_MAX);
    var arg_named_count: usize = 0;

    // replacement buf
    var buffer_replacement_frontier: usize = 0;
    var buffer_output_frontier: usize = 0;

    // FUNCTION NAME SETTER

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
    var fn_desc_bounds: types.Bounds = .{ .start = 0, .end = 0 };
    var fn_params_bounds: types.Bounds = .{ .start = 0, .end = 0 };
    if (finder.find_desc_bounds(
        buffer_header,
        fn_name[0..fn_name_len],
    )) |value| {
        fn_desc_bounds = value;
    } else {
        std.debug.print("fn_desc_bounds returned null\n", .{});
        return;
    }
    if (finder.find_params_bounds(
        buffer_header[fn_desc_bounds.start..fn_desc_bounds.end],
    )) |bounds_local| {
        fn_params_bounds.start = bounds_local.start + fn_desc_bounds.start;
        fn_params_bounds.end = bounds_local.end + fn_desc_bounds.start;
        std.debug.print(
            "Params block: [{s}]\n",
            .{buffer_header[fn_params_bounds.start..fn_params_bounds.end]},
        );
    } else {
        std.debug.print("find_params_bounds returned null\n", .{});
        return;
    }

    {
        var bounds_inner: types.Bounds = .{ .start = fn_params_bounds.start, .end = fn_params_bounds.end };
        while (true) {
            if (finder.get_named_argument(buffer_header, bounds_inner)) |value| {
                arg_named_store[arg_named_count] = value;
                arg_named_count += 1;
                bounds_inner.start = value.end;
            } else {
                std.debug.print("Number of args: {d}\n", .{arg_named_count});
                break;
            }
        }
    }
    {
        var index: usize = 0;
        while (index < arg_named_count) {
            const store = arg_named_store[index];
            std.debug.print("Arg {d}: [{s}]\n", .{
                index,
                buffer_header[store.start..store.end],
            });
            index += 1;
        }
    }

    if (arg_named_count != arg_nameless_count) {
        @panic("Number of named arguments and arguments to be named is not equal!\n\n");
    }

    // REPLACEMENT PROCESS
    std.mem.copyForwards(u8, buffer_replacement[buffer_replacement_frontier..], buffer_output[buffer_output_frontier..fn_bounds.start]);
    buffer_replacement_frontier = fn_bounds.end; //temp
    buffer_output_frontier = fn_bounds.end;

    //
    // Prints to stderr, ignoring potential errors.
    try cz_arg.bufferedPrint();
}
