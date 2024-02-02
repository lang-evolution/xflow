const std = @import("std");
const testing = std.testing;

alloc: std.mem.Allocator,

pub fn ParseResult(comptime T: type) void {
    return union(enum) {
        success: T,
        failure: struct { u64, []const u8 },
    };
}

const Parser = @This();

pub fn init(alloc: std.mem.Allocator) Parser {
    return Parser{ .alloc = alloc };
}

pub fn parse(self: Parser, src: []const u8) void {
    _ = self;
    _ = src;
}

test {
    try testing.expect(true);
}
