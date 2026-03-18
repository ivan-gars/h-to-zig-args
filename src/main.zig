const std = @import("std");
const cz_arg = @import("c_zig_header_argument_handler");
const finder = @import("finder.zig");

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

    while (args.next()) |argZt| {
        const arg: []const u8 = argZt[0..argZt.len];

        if (std.mem.eql(u8, arg, "--help") or std.mem.eql(u8, arg, "-h")) {
            std.debug.print("Usage: app [--help|-h] [{s} VALUE]\n", .{ARG_PATH_HEADER});
            return;
        } else if (std.mem.eql(u8, arg, ARG_PATH_HEADER)) {
            if (args.next()) |valueZt| {
                const value: []const u8 = valueZt[0..valueZt.len];

                std.debug.print("Header path: {s}\n", .{value});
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

                std.debug.print("End file path: {s}\n", .{value});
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

    // const buffer_header = try arena_fixed.alloc(u8, 2 * MB);
    const buffer_output = try arena_fixed.alloc(u8, 2 * MB);
    // const buffer_replacement = try arena_fixed.alloc(u8, 3 * MB);

    const file_header = try std.fs.cwd().openFile(arg_path_header, .{});
    defer file_header.close();
    const file_output = try std.fs.cwd().openFile(arg_path_output, .{});
    defer file_output.close();

    // const size_header = try file_header.read(buffer_header);
    const size_output = try file_output.read(buffer_output);
    std.debug.print("output file size: {d}\n", .{size_output});

    var fn_bounds: struct { usize, usize } = .{ 0, 0 };
    if (finder.find_fn_bounds(buffer_output, 0)) |value| {
        fn_bounds = value;
        std.debug.print(
            "Function found: {s}\n",
            .{buffer_output[fn_bounds.@"0"..fn_bounds.@"1"]},
        );
    } else {
        std.debug.print("fn_bounds is null\n", .{});
        return;
    }
    if (finder.get_fn_name(buffer_output[fn_bounds.@"0"..fn_bounds.@"1"])) |fn_name| {
        std.debug.print(
            "Function name: [{s}]\n\n",
            .{fn_name},
        );
    } else {
        std.debug.print("fn_name is null\n", .{});
        return;
    }

    // Prints to stderr, ignoring potential errors.
    try cz_arg.bufferedPrint();
}
