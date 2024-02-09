const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");

// Parser adapted from:
// https://github.com/lagmoellertim/pyCYK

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

const Combinations = struct {
    horizontal: std.ArrayList(Output),
    vertical: std.ArrayList(Output),
};

fn print_output_list(output_list: std.ArrayList(Output)) void {
    for (output_list.items) |output| {
        std.debug.print(" {s}, ", .{output.non_terminals.items});
    }    
}

fn getValidCombinations(self: *Parser, combinations: Combinations) !Output {
    var valid_combinations = .{ .non_terminals = std.ArrayList([]const u8).init(self.allocator) };

    const left_collection_set = combinations.horizontal;
    const right_collection_set = combinations.vertical;

    for (left_collection_set.items, 0..) |left_collection, num_collection| {
        const right_collection = right_collection_set.items[num_collection];
        for (left_collection.non_terminals.items) |left_item| {
            for (right_collection.non_terminals.items) |right_item| {
                // std.debug.print("left {s} / right {s}\n", .{ left_item, right_item });

                for (self.rules) |rule| {
                    if (rule.params.len == 2) {
                        switch (rule.params[0]) {
                            .non_terminal => |right_non_terminal| {
                                switch (rule.params[1]) {
                                    .non_terminal => |left_non_terminal| {
                                        if (std.mem.eql(u8, left_non_terminal, left_item) and std.mem.eql(u8, right_non_terminal, right_item)) {
                                            try valid_combinations.non_terminals.append(rule.head);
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

    return valid_combinations;
}

fn getCollectionSets(self: *Parser, x_position: usize, outer_x_offset: usize) !?Combinations {
    const full_table = self.table;

    var table_segment = std.ArrayList(std.ArrayList(Output)).init(self.allocator);

    var x_offset = outer_x_offset;
    var y_position: usize = 0;

    while (x_offset >= 2) {
        var item_set = std.ArrayList(Output).init(self.allocator);
        for (x_position..x_position + x_offset) |x| {
            // TODO - may be wrong order of coordinates
            try item_set.append(full_table[triangularTableIndex(self.dimensions, y_position, x)]);
        }
        if (x_offset > item_set.items.len) {
            return null;
        }
        try table_segment.append(item_set);
        x_offset -= 1;
        y_position += 1;
    }

    var vertical_combinations = std.ArrayList(Output).init(self.allocator);
    var horizontal_combinations = std.ArrayList(Output).init(self.allocator);

    for (table_segment.items) |item| {
        try vertical_combinations.append(item.items[0]);
        try horizontal_combinations.append(item.getLast());
    }

    std.mem.reverse(Output, vertical_combinations.items);

    return Combinations{
        .horizontal = horizontal_combinations,
        .vertical = vertical_combinations,
    };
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

    for (2..self.tokens.items.len + 1) |x_offset| {
        self.row_index += 1;
        self.col_index = 0;

        for (0..self.tokens.items.len) |x_position| {
            if (try self.getCollectionSets(x_position, x_offset)) |collection_sets| {
                
                std.debug.print("\n\n [", .{});
                print_output_list(collection_sets.horizontal);
                std.debug.print("] , [ ", .{});
                print_output_list(collection_sets.vertical);
                std.debug.print(" ] \n--------", .{});
                
                self.table[triangularTableIndex(self.dimensions, self.row_index, self.col_index)] = try self.getValidCombinations(collection_sets);
                self.col_index += 1;
            } else {
                std.debug.print("\n\nNONE", .{});
                std.debug.print("\n--------\n\n", .{});
            }
        }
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

    return parser.table[triangularTableIndex(dimensions, 0, dimensions - 1)];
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
    try testing.expectEqual(0, triangularTableIndex(4, 0, 0));

    try testing.expectEqual(1, triangularTableIndex(4, 0, 1));

    try testing.expectEqual(4, triangularTableIndex(4, 1, 1));

    try testing.expectEqual(7, triangularTableIndex(4, 2, 2));
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const rules: []Rule = comptime Rule.to_rules(.{
        // .{ "start", .{"relation"} },
        // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
        // .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        // .{ "attributes", .{"attribute"} },
        // .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },

        .{ "five", .{ "four", "one" } },
        .{ "four", .{ "one", "two" } },
        .{ "one", .{V.IDENTIFIER} },
        .{ "two", .{V.LEFT_BRACE} },
        // .{ "three", .{V.IDENTIFIER} },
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
    // _ = actual;
    std.debug.print("{s}\n", .{actual});
}
