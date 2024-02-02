const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");

name: []const u8,
value: []const u8,

pub fn dontignore() void {}

const Attribute = @This();

pub fn parse(parser: *Parser) Parser.ParseResult(Attribute) {
    parser.offset += 1;
    return .{ .success = Attribute{ .name = "", .value = "" } };
}

test {
    var parser = Parser.init("class=\"a\"");
    _ = parse(&parser);

    try testing.expect(true);
}
