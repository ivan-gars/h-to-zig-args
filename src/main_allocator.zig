const std = @import("std");
const constants = @import("config.zig");

// backing buffer
var base_buffer: [constants.MAIN_ALLOC_SIZE]u8 = undefined;

// arena on top of it
var fba: std.heap.FixedBufferAllocator = undefined;

var base_alloc: std.mem.Allocator = undefined;

pub fn init() void {
    fba = std.heap.FixedBufferAllocator.init(&base_buffer);
    base_alloc = fba.allocator();
}

/// INFO: main allocator that should contain almost all values
pub fn allocator() std.mem.Allocator {
    return base_alloc;
}

const TempArena = struct {
    arena: std.heap.ArenaAllocator,

    pub fn deinit(self: *TempArena) void {
        self.arena.deinit();
    }
};

/// INFO: allocator for small scopes to limit mem use, intended for quick repeated tasks.
/// WARN: To use in LIMITED SCOPE ONLY! Util functions and simple scoped loops are fine.
/// IF YOU PASS IT AS ARGUMENT YOU'RE DOING SOMETHING WRONG AND SHOULD BE ASHAMED OF YOURSELF
pub fn temporary() TempArena {
    const arena = std.heap.ArenaAllocator.init(base_alloc);
    const temp_arena: TempArena = .{
        .arena = arena,
    };
    return temp_arena;
}
