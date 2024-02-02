const std = @import("std");
const testing = std.testing;
pub const Attribute = @import("./Parser/Attribute.zig");
pub const Element = @import("./Parser/Element.zig");

input: []const u8,
offset: u64,

pub fn ParseResult(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: struct { u64, []const u8 },
    };
}

const Parser = @This();

pub fn init(input: []const u8) Parser {
    return Parser{ .input = input, .offset = 0 };
}

pub fn parse(self: Parser, src: []const u8) ParseResult(Attribute) {
    return Attribute.parse(self, src);
}

test {
    Attribute.dontignore();
    Element.dontignore();
}
