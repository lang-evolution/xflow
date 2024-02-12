const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
rem_tokens: std.ArrayList(Token),

const Parser = @This();

fn parseInner(self: *Parser, comptime T: type) Location.DeepApplyLOC(T) {
    // if (T == []const u8) {

    // } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: Location.DeepApplyLOC(T) = undefined;
                
                inline for (str.fields) |field| {
                    @compileLog(field.type);
                    @field(result.value, field.name) = self.parseInner(field.type);
                }
                return result;
            },
            else => {
                unreachable;
            },
        }
    // }
}

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: std.ArrayList(Token)) Location.DeepApplyLOC(T) {
    var parser = Parser{ .allocator = allocator, .rem_tokens = tokens };
    std.mem.reverse(Token, parser.rem_tokens.items);

    return parser.parseInner(T);
}

const Attribute = union(enum) {
    _0: struct {
        *Attribute,
        V = V.COMMA,
        *Attribute,
    },
    _1: struct {
        V = V.IDENTIFIER,
        V = V.COLON,
        V = V.IDENTIFIER,
    },
};

const Relation = struct {
    name: V = V.IDENTIFIER,
    _0: V = V.LEFT_BRACE,
    _1: V = V.EOF,
    // attributes: []const Attribute,
};

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "rel0",
        .location = .{
            .offset_start = 0,
            .offset_end = 4,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 4,
        },
    });
    try tokens.append(.{
        .variant = V.LEFT_BRACE,
        .location = .{
            .offset_start = 4,
            .offset_end = 5,
            .line_start = 0,
            .line_end = 0,
            .column_start = 4,
            .column_end = 5,
        },
    });

    // // Attribute 0
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_type" });

    // // Attribute Separator
    // try tokens.append(.{ .variant = V.COMMA });

    // // Attribute 1
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_type" });

    // // // Relation continued
    // try tokens.append(.{ .variant = V.RIGHT_BRACE });

    try tokens.append(.{
        .variant = V.EOF,
        .location = .{
            .offset_start = 5,
            .offset_end = 6,
            .line_start = 0,
            .line_end = 0,
            .column_start = 5,
            .column_end = 6,
        },
    });

    const expected: Location.DeepApplyLOC(Relation) = undefined;
    const actual = parseLeaky(allocator, Relation, tokens);
    try testing.expectEqualDeep(expected, actual);
}
