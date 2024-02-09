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
dimensions: usize,

const Parser = @This();

const Output = struct {
    non_terminals: std.ArrayList([]const u8),
};

fn triangularTableSize(dim: usize) usize {
    return ((dim + 1) * dim) / 2;
}

fn triangularTableIndex(outer_dim: usize, outer_row: usize, outer_col: usize) usize {
    // upper triangular matrix
    if (outer_row == 0) {
        return outer_col;
    } else {
        const row: isize = @intCast(outer_row);
        const col: isize = @intCast(outer_col);
        const dim: isize = @intCast(outer_dim);
        
        return @intCast((dim * row - @divFloor(((row - 1) * row), 2)) + (col - row));
    }

    // for lower triangular matrix
    // return ((row + 1) * row) / 2 + col;
}

fn generateTable(self: *Parser) !void {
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
        self.table[triangularTableIndex(self.dimensions, 0, self.col_index)] = Output{ .non_terminals = valid_states };
        self.col_index += 1;
    }
}

pub fn parse(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !Output {
    const dimensions = tokens.items.len;
    var parser = Parser{
        .allocator = allocator,
        .table = try allocator.alloc(Output, triangularTableSize(dimensions)),
        .tokens = tokens,
        .rules = rules,
        .dimensions = dimensions,
    };

    try parser.generateTable();

    parser.printTable();

    return parser.table[triangularTableIndex(dimensions, dimensions - 1, dimensions - 1)];
}

fn printTable(self: *Parser) void {
    for (self.table) |item| {
        std.debug.print("{s} || ", .{item.non_terminals.items});
    }

    // std.debug.print("\n\n", .{});

    for (0..self.dimensions) |row_index| {
        std.debug.print("\n", .{});
        for (0..self.dimensions) |col_index| {
            if (row_index <= col_index) {
                std.debug.print("{s} || ", .{
                    // row_index,
                    // col_index,
                    // triangularTableIndex(col_index, row_index),
                    self.table[triangularTableIndex(self.dimensions, row_index, col_index)].non_terminals.items,
                });
                // std.debug.print("\n\n{},{} - {}\n{s} || ", .{
                //     row_index,
                //     col_index,
                //     triangularTableIndex(col_index, row_index),
                //     self.table[triangularTableIndex(col_index, row_index)].non_terminals.items,
                // });
            } else {
                std.debug.print("<E> || ", .{});
            }
        }
        std.debug.print("\n", .{});
    }
}

test "triangularTableIndex" {
    // try testing.expectEqual(0, triangularTableIndex(0, 0));

    // try testing.expectEqual(1, triangularTableIndex(0, 1));

    // try testing.expectEqual(2, triangularTableIndex(1, 1));

    // try testing.expectEqual(5, triangularTableIndex(2, 2));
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

        .{ "start", .{V.IDENTIFIER} },
        .{ "start", .{V.LEFT_BRACE} },
        .{ "start", .{V.LEFT_BRACE} },
    });

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

    // Attribute 0
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_type" });

    // // Attribute Separator
    // try tokens.append(.{ .variant = V.COMMA });

    // // Attribute 1
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_type" });

    // // Relation continued
    // try tokens.append(.{ .variant = V.RIGHT_BRACE });
    // try tokens.append(.{ .variant = V.EOF });

    const actual = (try parse(allocator, rules, tokens)).non_terminals.items;
    _ = actual;
    // std.debug.print("{any}\n", .{actual});
}
