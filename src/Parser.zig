const std = @import("std");
const testing = std.testing;
const Attribute = @import("./Parser/Attribute.zig");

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
    // const input = "";
    // const parser = Parser.init(input);

    // const expected = ParseResult(Attribute){ .success = Attribute{ .name = "", .value = "" } };
    // try testing.expectEqualDeep(parser.parse(input), expected);
}
