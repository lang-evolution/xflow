const std = @import("std");
const testing = std.testing;
pub const Attribute = @import("./Parser/Attribute.zig");
pub const Element = @import("./Parser/Element.zig");
pub const Relation = @import("./Parser/Relation.zig");

alloc: std.mem.Allocator,
input: []const u8,
offset: u64,

pub fn Result(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: struct { u64, []const u8 },
    };
}

pub fn print_result_error(comptime T: type, result: Result(T)) void {
    switch(result) {
        .failure => |err| std.debug.print("offset: {}, message: {s}\n", .{err[0], err[1]}),
        else => {},
    }
}

const Parser = @This();

pub fn init(alloc: std.mem.Allocator, input: []const u8) Parser {
    return Parser{
        .alloc = alloc,
        .input = input,
        .offset = 0,
    };
}

test {
    testing.refAllDeclsRecursive(@This());
}
