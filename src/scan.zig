const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");

pub fn scan(alloc: std.mem.Allocator, input: []const u8) std.ArrayList(Token) {
    _ = input;
    return std.ArrayList(Token).init(alloc);
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const expected = std.ArrayList(Token).init(alloc);
    const actual = scan(alloc, "value");
    try testing.expectEqualDeep(expected, actual);
}
