const std = @import("std");
const testing = std.testing;
const Attribute = @import("./Parser/Attribute.zig");

alloc: std.mem.Allocator,

pub fn ParseResult(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: struct { u64, []const u8 },
    };
}

const Parser = @This();

pub fn init(alloc: std.mem.Allocator) Parser {
    return Parser{ .alloc = alloc };
}

pub fn parse(self: Parser, src: []const u8) ParseResult(Attribute) {
    return Attribute.parse(self, src);
}

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const parser = Parser.init(alloc);
    try testing.expectEqualDeep(parser.parse(""), ParseResult(Attribute){ .success = Attribute{ .name = "", .value = "" } });
}
