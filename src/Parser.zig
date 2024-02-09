const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
table: []Output,
tokens: std.ArrayList(Token),
rules: []const Rule,
row_index: usize = 0,
col_index: usize = 0,

const Parser = @This();

const Output = struct {
    // symbols: std.ArrayList(Symbol),
    non_terminals: std.ArrayList([]const u8),
};

fn triangularTableSize(dim: usize) usize {
    return (dim + 1) * (dim / 2);
}

pub fn triangularTableIndex(row: usize, col: usize) usize {
    if (row == 0) {
        return col;
    } else {
        return triangularTableSize(row - 1) + col;
    }
}

pub fn generateTable(self: *Parser) !void {
    for (0..self.table.len) |table_index| {
        self.table[table_index] = Output{ .non_terminals = std.ArrayList([]const u8).init(self.allocator) };
    }

    for (self.tokens.items) |token| {
        var valid_states = std.ArrayList([]const u8).init(self.allocator);

        for (self.rules) |rule| {
            const key = rule.head;

            if (rule.params.len == 1) {
                switch (rule.params[0]) {
                    .terminal => |variant| {
                        if (variant == token.variant) {
                            try valid_states.append(key);
                        }
                    },
                    else => {},
                }
            }
        }

        self.table[triangularTableIndex(0, self.col_index)] = Output{ .non_terminals = valid_states };
        self.col_index += 1;
    }
}

pub fn parse(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !Output {
    const dimension = tokens.items.len;
    var parser = Parser{
        .allocator = allocator,
        .table = try allocator.alloc(Output, triangularTableSize(dimension)),
        .tokens = tokens,
        .rules = rules,
    };

    try parser.generateTable();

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
