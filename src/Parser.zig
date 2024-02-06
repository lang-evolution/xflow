const std = @import("std");
const testing = std.testing;
// const NormalizeRules = @import("./NormalizeRules.zig");
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Location = @import("./Location.zig");

alloc: std.mem.Allocator,
tokens: std.ArrayList(Token),
offset: u64 = 0,

const Parser = @This();

pub fn LOC(comptime T: type) type {
    return struct {
        value: T,
        location: Location,
    };
}

const Relation = LOC(struct {
    head_name: LOC([]const u8),
    head_attributes: LOC([]Attribute),
});

const Attribute = LOC(struct {
    LOC([]const u8),
    LOC([]const u8),
});

// const Output = struct {
//     non_terminal: []const u8,
//     lexemes: std.ArrayList([]const u8),
//     children: std.ArrayList(std.ArrayList(Output)),
// };

pub fn Result(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: struct {
            expected: V,
            found: Token,
        },
    };
}

const RULES: []Rule = Rule.to_rules(.{
    // .{ "start", .{"relation"} },
    // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
    // .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
    // .{ "attributes", .{"attribute"} },
    // .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },

    .{ "start", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
});

fn parse_inner(self: *Parser, comptime T: type) void {
    _ = self;
    _ = T;
}

pub fn parse(comptime T: type, alloc: std.mem.Allocator, tokens: std.ArrayList(Token)) Result(T) {
    var parser = Parser{ .tokens = tokens, .alloc = alloc };

    parser.parse_inner(T);

    return .{ .failure = .{ .expected = V.IDENTIFIER, .found = tokens.getLast() } };
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "hello",
        .location = undefined,
    });
    try tokens.append(.{
        .variant = V.COLON,
        .lexeme = null,
        .location = undefined,
    });
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "dude",
        .location = undefined,
    });
    try tokens.append(.{
        .variant = V.EOF,
        .lexeme = null,
        .location = undefined,
    });

    const expected: Result(LOC([]Attribute)) = .{ .success = .{
        .value = &.{},
        .location = undefined,
    } };

    const actual = parse(LOC([]Attribute), alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}
