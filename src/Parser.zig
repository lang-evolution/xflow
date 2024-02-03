const std = @import("std");
const testing = std.testing;
pub const Attribute = @import("./Parser/Attribute.zig");
pub const Element = @import("./Parser/Element.zig");

// arena: std.heap.ArenaAllocator,
alloc: std.mem.Allocator,
input: []const u8,
offset: u64,

pub fn Result(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: struct { u64, []const u8 },
    };
}

const Parser = @This();

// TODO cleanup memory leak
pub fn init(alloc: std.mem.Allocator, input: []const u8) Parser {
    // const arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    // const alloc = arena.allocator();

    return Parser{
        // .alloc = std.heap.page_allocator,
        .alloc = alloc,
        // .arena = arena,
        .input = input,
        .offset = 0,
    };
}

test {
    testing.refAllDeclsRecursive(@This());
}
