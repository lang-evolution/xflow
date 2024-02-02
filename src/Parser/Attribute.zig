const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");

name: []const u8,
value: []const u8,

pub fn dontignore() void {}

const State = enum {
    not_started,
    started_name,
    finished_name,
    started_value,
    finished_value,
};

const Attribute = @This();

pub fn parse(parser: *Parser) Parser.ParseResult(Attribute) {
    var offset = parser.offset;
    var state = State.not_started;

    var name: []const u8 = "";
    // var value = "";

    while (offset < parser.input.len) {
        const c = parser.input[offset];
        switch (state) {
            .not_started => {
                if (ascii.isAlphanumeric(c)) {
                    state = State.started_name;
                }
            },
            .started_name => {
                if (!ascii.isAlphanumeric(c)) {
                    name = parser.input[0..offset];
                    state = State.finished_name;
                }
            },
            else => {},
        }
        std.debug.print("{c}\n", .{parser.input[offset]});
        offset += 1;
    }
    

    std.debug.print("name: {s}\n", .{name});
    

    return .{ .success = Attribute{ .name = "", .value = "" } };
}

test {
    var parser = Parser.init("class=\"a\"");
    _ = parse(&parser);

    try testing.expect(true);
}
