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
        value: T = undefined,
        location: Location = undefined,
    };
}

const Relation = LOC(struct {
    head_name: LOC([]const u8),
    head_attributes: LOC([]Attribute),
});

const Attribute = LOC(struct {
    name: LOC([]const u8) = .{ .value = "", .location = undefined },
    ty: LOC([]const u8) = .{ .value = "", .location = undefined },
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

fn parse_rule(self: *Parser, comptime T: type, rule: Rule) !Result(T) {
    var inner_offset = self.offset;

    const typeInfo = @typeInfo(T);
    const fields = typeInfo.Struct.fields;

    const value_type = fields[0].type;
    const value_type_info = @typeInfo(value_type);

    // TODO move this to other function
    const value = switch (value_type_info) {
        .Struct => |_| value_type{},
        // TODO move this to other function
        .Pointer => |pointer| try self.alloc.alloc(pointer.child, 1),
        else => @compileError("Expected LOC of type struct or slice"),
    };

    const output = .{
        .value = value,
        .location = undefined,
    };

    // @field(output, "value") = undefined;

    // var lexemes: [typeInfo.Struct.fields.

    while (self.tokens.items[inner_offset].variant != V.EOF and inner_offset < rule.params.len) {
        const token = self.tokens.items[inner_offset];
        const param = rule.params[inner_offset];

        switch (param) {
            .terminal => |variant| {
                if (token.variant != variant) {
                    return .{ .failure = .{ .expected = variant, .found = token } };
                } else {
                    if (inner_offset + 1 == rule.params.len) {
                        std.debug.print("asdf\n", .{});
                    }
                }
            },
            .non_terminal => |_| {},
        }

        inner_offset += 1;
    }

    return .{ .success = output };
}

pub fn parse(comptime T: type, alloc: std.mem.Allocator, tokens: std.ArrayList(Token)) !Result(T) {
    var parser = Parser{ .tokens = tokens, .alloc = alloc };

    const result = parser.parse_rule(T, RULES[0]);

    return result;

    // return .{ .failure = .{ .expected = V.IDENTIFIER, .found = tokens.getLast() } };
}

test "Failed parsing" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);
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

    const expected: Result(Attribute) = .{ .failure = .{ .expected = V.IDENTIFIER, .found = tokens.items[0] } };

    const actual = try parse(Attribute, alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}

test "Successful parsing" {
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

    const attribute = Attribute{};

    const expected: Result(Attribute) = .{ .success = attribute };

    const actual = try parse(Attribute, alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}
