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
            std.debug.print(
                "Usage: app [--help|-h] [{s} PATH_TO_HEADER_DUMP] [{s} PATH_TO_OUTPUT_FILE]\n",
                .{ ARG_PATH_HEADER, ARG_PATH_OUTPUT },
            );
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
    const file_replacement = try std.fs.cwd().createFile("tmp_replacement.zig", .{});

    const size_header = try file_header.read(buffer_header);
    const size_output = try file_output.read(buffer_output);
    std.debug.print("Output file size: {d}\nHeader file size: {d}\n", .{ size_output, size_header });

    // PERSISTENT VARIABLES IN MAIN LOOP
    var fn_bounds: types.Bounds = .{
        .start = 0,
        .end = 0,
    };
    const fn_name = try alloc_fixed.alloc(u8, 50); //up to 50 char sounds reasonable
    var fn_name_len: usize = 0;

    // args
    const ARGS_COUNT_MAX = constants.ARGS_COUNT_MAX;
    const arg_nameless_store = try alloc_fixed.alloc(types.NamelessStore, ARGS_COUNT_MAX);
    const arg_named_store = try alloc_fixed.alloc(types.Bounds, ARGS_COUNT_MAX);

    // replacement buf
    var buffer_replacement_frontier: usize = 0;
    var buffer_output_frontier: usize = 0;

    // FUNCTION NAME SETTER

    while (finder.find_fn_bounds(buffer_output, buffer_output_frontier)) |fn_bounds_val| {
        var arg_nameless_instances: usize = 0;
        var arg_nameless_count: usize = 0;
        var arg_named_count: usize = 0;

        fn_bounds = fn_bounds_val;
        std.debug.print(
            "\n\n===================\nFunction found: {s}\nIn bounds [{d}|{d}]\n\n",
            .{ buffer_output[fn_bounds.start..fn_bounds.end], fn_bounds.start, fn_bounds.end },
        );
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
                    var dupe_index: ?usize = null;
                    const str_candidate = buffer_output[value.start..value.end];
                    for (arg_strings, 0..) |existing, index| {
                        if (std.mem.eql(u8, existing, str_candidate)) {
                            dupe_index = index;
                            break;
                        }
                    }
                    if (dupe_index) |index| {
                        arg_nameless_store[arg_nameless_count].replacementIndex = index;
                    } else {
                        arg_strings[arg_nameless_instances] = str_candidate;
                        arg_nameless_store[arg_nameless_count].replacementIndex = arg_nameless_instances;
                        arg_nameless_instances += 1;
                    }
                    arg_nameless_store[arg_nameless_count].bounds = value;
                    arg_nameless_count += 1;
                    bounds_inner.start = value.end;
                } else {
                    std.debug.print("Number of args: {d}\n", .{arg_nameless_instances});
                    break;
                }
            }
        }

        {
            var index: usize = 0;
            while (index < arg_nameless_count) {
                const store = arg_nameless_store[index];
                std.debug.print("Arg {d}: [{s}] | replacementIndex: {d}\n", .{
                    index,
                    buffer_output[store.bounds.start..store.bounds.end],
                    store.replacementIndex,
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

        if (arg_named_count != arg_nameless_instances) {
            @panic("Number of named arguments and arguments to be named is not equal!\n\n");
        }

        // REPLACEMENT PROCESS

        {
            var temp_arena = alloc_main.temporary();
            defer temp_arena.deinit();

            var i: usize = 0;
            while (i < arg_nameless_count) {
                const nameless_store = arg_nameless_store[i];
                const bounds = nameless_store.bounds;
                // std.debug.print(
                //     "bounds: [{d}/{d}]\nStart: {d}\n",
                //     .{
                //         bounds.start,
                //         bounds.end,
                //         fn_bounds.start,
                //     },
                // );
                const replacementIndex = nameless_store.replacementIndex;
                const unchanged_len = bounds.start - buffer_output_frontier;

                const replacement_candidate = buffer_header[arg_named_store[replacementIndex].start..arg_named_store[replacementIndex].end];
                var replacement: []u8 = replacement_candidate;
                if (utils.isBadZigIdentifierName(replacement_candidate)) {
                    replacement = std.fmt.allocPrint(
                        temp_arena.arena.allocator(),
                        "{s}_arg",
                        .{replacement_candidate},
                    ) catch {
                        std.debug.print("ALLOCATION FAILED ON temp_arena\n", .{});
                        return;
                    };
                }

                const change_replacement_start = buffer_replacement_frontier + unchanged_len;
                const change_replacement_end = change_replacement_start + replacement.len;

                // std.debug.print("REPLACEMENT: [{s}] with [{s}]\n", .{
                //     buffer_output[bounds.start..bounds.end],
                //     replacement,
                // });
                // std.debug.print("change_replacement:[{d}/{d}]\n unchanged_len: {d}\n", .{
                //     change_replacement_start,
                //     change_replacement_end,
                //     unchanged_len,
                // });

                std.mem.copyForwards(
                    u8,
                    buffer_replacement[buffer_replacement_frontier..change_replacement_start],
                    buffer_output[buffer_output_frontier..bounds.start],
                );
                std.mem.copyForwards(
                    u8,
                    buffer_replacement[change_replacement_start..change_replacement_end],
                    replacement,
                );
                buffer_replacement_frontier = change_replacement_end;
                buffer_output_frontier = bounds.end;
                i += 1;
            }
        }
        // std.debug.print("RESULT: {s}\n", .{buffer_replacement[]})
    }

    // WRITE FINAL
    const leftover_bytes = size_output - buffer_output_frontier;
    const buffer_replacement_end = buffer_replacement_frontier + leftover_bytes;
    std.mem.copyForwards(
        u8,
        buffer_replacement[buffer_replacement_frontier..buffer_replacement_end],
        buffer_output[buffer_output_frontier .. buffer_output_frontier + leftover_bytes],
    );
    const bytes_written = try file_replacement.write(buffer_replacement[0..buffer_replacement_end]);
    std.debug.print("Bytes written: {d}\nOrig size: {d}\n", .{ bytes_written, size_output });
}
