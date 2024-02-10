const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");
const NormalizeRules = @import("./NormalizeRules.zig");

allocator: std.mem.Allocator,
table: []Output,
tokens: std.ArrayList(Token),
rules: []const Rule,
dimensions: usize,

const Parser = @This();

pub const Failure = struct {
    expected: []const Symbol,
    found: Token,
};

const Output = struct {
    results: std.ArrayList([]const u8),
    failures: std.ArrayList(Failure),
};

fn triangularTableSize(dim: usize) usize {
    return ((dim + 1) * dim) / 2;
}

fn triangularTableIndex(outer_dim: usize, outer_row: usize, outer_col: usize) usize {
    // upper triangular matrix
    const row: isize = @intCast(outer_row);
    const col: isize = @intCast(outer_col);
    const dim: isize = @intCast(outer_dim);

    return @intCast((dim * row - @divFloor(((row - 1) * row), 2)) + (col - row));

    // for lower triangular matrix
    // return ((row + 1) * row) / 2 + col;
}

const Combinations = struct {
    horizontal: std.ArrayList(Output),
    vertical: std.ArrayList(Output),
};

fn printOutputList(output_list: std.ArrayList(Output)) void {
    for (output_list.items) |output| {
        std.debug.print(" {s}, ", .{output.items});
    }
}

// https://www.geeksforgeeks.org/cyk-algorithm-for-context-free-grammar/
fn generateTable(self: *Parser) !void {
    for (0..self.table.len) |table_index| {
        self.table[table_index] = Output{
            .results = std.ArrayList([]const u8).init(self.allocator),
            .failures = std.ArrayList(Failure).init(self.allocator),
        };
    }

    for (self.tokens.items, 0..) |token, token_index| {
        for (self.rules) |rule| {
            if (rule.params.len == 1) {
                switch (rule.params[0]) {
                    .terminal => |variant| {
                        if (variant == token.variant) {
                            try self.table[triangularTableIndex(self.dimensions, token_index, token_index)].results.append(rule.head);
                        }
                    },
                    else => {},
                }
            }
        }
    }

    for (2..self.dimensions + 1) |l| {
        for (1..self.dimensions - l + 2) |i| {
            const j = i + l - 1;

            for (i..j) |k| {
                for (self.rules) |rule| {
                    if (rule.params.len == 2) {
                        switch (rule.params[0]) {
                            .non_terminal => |left_nt| {
                                switch (rule.params[1]) {
                                    .non_terminal => |right_nt| {
                                        // the geeksforgeeks example uses 1-indexed values
                                        const act_i = i - 1;
                                        const act_j = j - 1;
                                        const act_k = k - 1;

                                        const i_k = self.table[triangularTableIndex(self.dimensions, act_i, act_k)];
                                        var left_exists = false;
                                        var right_exists = false;

                                        for (i_k.results.items) |left_nt_existing| {
                                            if (std.mem.eql(u8, left_nt_existing, left_nt)) {
                                                left_exists = true;
                                                break;
                                            }
                                        }

                                        const k_j = self.table[triangularTableIndex(self.dimensions, act_k + 1, act_j)];
                                        for (k_j.results.items) |right_nt_existing| {
                                            if (std.mem.eql(u8, right_nt_existing, right_nt)) {
                                                right_exists = true;
                                                break;
                                            }
                                        }

                                        if (left_exists and right_exists) {
                                            try self.table[triangularTableIndex(self.dimensions, act_i, act_j)].results.append(rule.head);
                                        }
                                    },
                                    else => {},
                                }
                            },
                            else => {},
                        }
                    }
                }
            }
        }
    }
}

// 'Leaky' means it does not clean up its allocations
// use an ArenaAllocator in conjunction with this function
pub fn parseLeaky(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !Output {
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

    return parser.table[triangularTableIndex(dimensions, 0, dimensions - 1)];
}

fn printTable(self: *Parser) void {
    for (0..self.dimensions) |row_index| {
        std.debug.print("\n", .{});
        for (0..self.dimensions) |col_index| {
            if (row_index <= col_index) {
                std.debug.print("{s} || ", .{self.table[triangularTableIndex(self.dimensions, row_index, col_index)].results.items});
            } else {
                std.debug.print("<E> || ", .{});
            }
        }
        std.debug.print("\n", .{});
    }
}

test "triangularTableIndex" {
    try testing.expectEqual(0, triangularTableIndex(4, 0, 0));

    try testing.expectEqual(1, triangularTableIndex(4, 0, 1));

    try testing.expectEqual(4, triangularTableIndex(4, 1, 1));

    try testing.expectEqual(7, triangularTableIndex(4, 2, 2));
}

test "error" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const rules: []Rule = comptime Rule.toRules(.{
        // .{ "five", .{ "four", "one" } },
        .{ "four", .{ "one", "two" } },
        .{ "one", .{V.IDENTIFIER} },
        .{ "two", .{V.LEFT_BRACE} },
    });

    var tokens = std.ArrayList(Token).init(allocator);
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });

    const actual = (try parseLeaky(allocator, rules, tokens)).results.items;
    _ = actual;
    // try testing.expectEqual("five", actual[0]);
}

test "numbers" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const rules: []Rule = comptime Rule.toRules(.{
        .{ "five", .{ "four", "one" } },
        .{ "four", .{ "one", "two" } },
        .{ "one", .{V.IDENTIFIER} },
        .{ "two", .{V.LEFT_BRACE} },
    });

    var tokens = std.ArrayList(Token).init(allocator);
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });

    const actual = (try parseLeaky(allocator, rules, tokens)).results.items;
    try testing.expectEqual("five", actual[0]);
}

test "relation" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const rules: []Rule = comptime NormalizeRules.normalize(Rule.toRules(.{
        .{ "start", .{"relation"} },
        .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE, V.EOF } },
        .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        .{ "attributes", .{"attribute"} },
        .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    }));

    Rule.printRules(rules);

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

    // // Relation continued
    try tokens.append(.{ .variant = V.RIGHT_BRACE });
    try tokens.append(.{ .variant = V.EOF });

    const actual = (try parseLeaky(allocator, rules, tokens)).results.items;
    try testing.expectEqual("start", actual[0]);
}
