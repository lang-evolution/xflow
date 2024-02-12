const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,

fn Terminal(comptime _: V) void {}
fn LexicalTerminal(comptime _: V) type {
    return []const u8;
}

const Attribute = union(enum) {
    _0: struct {
        *Attribute,
        Terminal(V.COMMA),
        *Attribute,
    },
    _1: struct {
        LexicalTerminal(V.IDENTIFIER),
        Terminal(V.COLON),
        LexicalTerminal(V.IDENTIFIER),
    },
};

const Relation = struct {
    name: LexicalTerminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    _1: Terminal(V.EOF),
    // attributes: []const Attribute,
};

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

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
    
    try tokens.append(.{ .variant = V.EOF });
}
