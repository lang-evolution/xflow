const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");

name: []const u8,
value: []const u8,

const State = enum {
    not_started,
    name,
    equals,
    value,
};

const Attribute = @This();

pub fn parse(parser: *Parser) Parser.Result(Attribute) {
    var offset = parser.offset;
    var state = State.not_started;
    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    var name: []const u8 = "";
    var value: []const u8 = "";

    var quote_char: u8 = 0;

    while (offset < parser.input.len) {
        const c = parser.input[offset];
        switch (state) {
            .not_started => {
                if (!ascii.isWhitespace(c)) {
                    state = State.name;
                    start_offset = offset;
                }
            },
            .name => {
                if (c == '=') {
                    if (end_offset == 0) {
                        return .{ .failure = .{ offset, "Expected attribute name before '=' character" } };
                    } else {
                        name = parser.input[start_offset .. end_offset + 1];
                        state = State.equals;
                    }
                } else if (!ascii.isWhitespace(c)) {
                    end_offset = offset;
                }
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
                    value = parser.input[start_offset + 1 .. offset];

                    parser.offset = offset;
                    return .{ .success = Attribute{ .name = name, .value = value } };
                }
            },
        }
        offset += 1;
    }

    const error_message: []const u8 = switch (state) {
        .not_started => "Expected non-whitespace character",
        .name => "Expected '=' character",
        .equals => "Expected opening double or single quotes",
        .value => "Expected closing double or single quotes",
    };

    return .{ .failure = .{ offset, error_message } };
}

test "Correct" {
    var parser = Parser.init(testing.allocator, "   class  = \"asdf\"  ");

    const expected = Parser.Result(Attribute){
        .success = .{ .name = "class", .value = "asdf" },
    };

    try testing.expectEqualDeep(expected, parse(&parser));
}

test "Missing Equals" {
    var parser = Parser.init(testing.allocator, "   class");

    const expected = Parser.Result(Attribute){
        .failure = .{ 8, "Expected '=' character" },
    };

    try testing.expectEqualDeep(expected, parse(&parser));
}
