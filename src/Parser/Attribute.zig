const Parser = @import("../Parser.zig");

name: []const u8,
value: []const u8,

const Attribute = @This();

pub fn parse(_: Parser, _: []const u8) Parser.ParseResult(Attribute) {
    return .{ .success = Attribute{ .name = "", .value = "" } };
}
