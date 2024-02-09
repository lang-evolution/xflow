const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
table: []Output,
rules: []const Rule,

const Parser = @This();

const Output = struct {
    non_terminals: std.ArrayList([]const u8),
};

fn triangularTableSize(dim: usize) usize {
    return (dim + 1) * (dim / 2);
}

pub fn triangularTableIndex(row: usize, col: usize) usize {
    return triangularTableSize(row - 1) + col;
}

pub fn generateTable(self: *Parser) void {
    self.table[50] = Output{ .non_terminals = std.ArrayList([]const u8).init(self.allocator) };
    // _ = self;
}

pub fn parse(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !Output {
    const dimension = tokens.items.len;
    var parser = Parser{
        .allocator = allocator,
        .table = try allocator.alloc(Output, triangularTableSize(dimension)),
        .rules = rules,
    };

    parser.generateTable();

    return parser.table[triangularTableIndex(dimension - 1, dimension - 1)];
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const rules: []Rule = comptime Rule.to_rules(.{
        .{ "start", .{"relation"} },
        .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
        .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        .{ "attributes", .{"attribute"} },
        .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    });

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

    // Attribute 0
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_type" });

    // Attribute Separator
    try tokens.append(.{ .variant = V.COMMA });

    // Attribute 1
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_name" });
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_type" });

    // Relation continued
    try tokens.append(.{ .variant = V.RIGHT_BRACE });
    try tokens.append(.{ .variant = V.EOF });

    const actual = (try parse(allocator, rules, tokens)).non_terminals.items;
    std.debug.print("{any}\n", .{actual});
}
