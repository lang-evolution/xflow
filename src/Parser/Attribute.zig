const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");

name: []const u8,
value: []const u8,

pub fn dontignore() void {}

const State = enum {
    not_started,
    name,
    equals,
    value,
};

const Attribute = @This();

pub fn parse(parser: *Parser) Parser.ParseResult(Attribute) {
    var offset = parser.offset;
    var state = State.not_started;
    var start_offset: u64 = 0;

    var name: []const u8 = "";
    var value: []const u8 = "";
    value = "1";

    var quote_char: u8 = 0;

    while (offset < parser.input.len) {
        const c = parser.input[offset];
        switch (state) {
            .not_started => {
                if (ascii.isAlphanumeric(c)) {
                    state = State.name;
                    start_offset = offset;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected a valid attribute name" } };
                }
            },
            .name => {
                if (c == '=') {
                    name = parser.input[start_offset..offset];
                    state = State.equals;
                }
                // else if (!ascii.isWhitespace(c)) {
                //     return .{ .failure = .{ offset, "Expected '=' char" } };
                // }
            },
            .equals => {
                if (c == '"' or c == '\'') {
                    quote_char = c;
                    start_offset = offset;
                    state = State.value;
                }
            },
            .value => {
                if (c == quote_char) {
                    value = parser.input[start_offset + 1..offset];
                    return .{ .success = Attribute{ .name = name, .value = value } };
                }
            },
        }
        offset += 1;
    }

    return .{ .success = Attribute{ .name = name, .value = "" } };
}

test {
    var parser = Parser.init("   class=\"asdf\"");

    const expected = Parser.ParseResult(Attribute){
        .success = .{ .name = "class", .value = "asdf" },
    };

    try testing.expectEqualDeep(expected, parse(&parser));
}
