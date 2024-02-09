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
table: std.ArrayList(std.ArrayList(Output)),
tokens: std.ArrayList(Token),
rules: []const Rule,
dimensions: usize,

const Parser = @This();

const Output = struct {
    non_terminals: std.ArrayList([]const u8),
};

const Combinations = struct {
    horizontal: std.ArrayList(Output),
    vertical: std.ArrayList(Output),
};

fn printOutputList(output_list: std.ArrayList(Output)) void {
    for (output_list.items) |output| {
        std.debug.print(" {s}, ", .{output.non_terminals.items});
    }
}

fn getValidCombinations(self: *Parser, combinations: Combinations) !Output {
    var valid_combinations = .{ .non_terminals = std.ArrayList([]const u8).init(self.allocator) };

    const left_collection_set = combinations.horizontal;
    const right_collection_set = combinations.vertical;

    // std.debug.print("\n COMBINATIONS", .{});
    // printOutputList(combinations.vertical);
    // printOutputList(combinations.horizontal);
    // std.debug.print("\n COMBINATIONS END", .{});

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

    // std.debug.print("\n {s} \n", .{valid_combinations.non_terminals.items});

    return valid_combinations;
}

fn getCollectionSets(self: *Parser, x_position: usize, outer_x_offset: usize) !?Combinations {
    const full_table = self.table;

    var table_segment = std.ArrayList(std.ArrayList(Output)).init(self.allocator);

    var x_offset = outer_x_offset;
    var y_position: usize = 0;

    while (x_offset >= 2) {
        const item_set = full_table.items[y_position].items[x_position .. x_position + x_offset];

        // std.debug.print("\n{} - {}\n", .{x_position, x_position + x_offset});
        // std.debug.print("\n", .{});
        // printOutputList(item_set);
        // std.debug.print("\n", .{});
        // self.printTable();

        if (x_offset > item_set.len) {
            return null;
        }

        var item_set_array = std.ArrayList(Output).init(self.allocator);
        try item_set_array.appendSlice(item_set);
        try table_segment.append(item_set_array);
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
    try self.table.append(std.ArrayList(Output).init(self.allocator));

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
        try self.table.items[0].append(Output{ .non_terminals = valid_states });
    }

    for (2..self.tokens.items.len + 1) |x_offset| {
        try self.table.append(std.ArrayList(Output).init(self.allocator));

        for (0..self.tokens.items.len) |x_position| {
            if (try self.getCollectionSets(x_position, x_offset)) |collection_sets| {

                // std.debug.print("\n\n [", .{});
                // printOutputList(collection_sets.horizontal);
                // std.debug.print("] , [ ", .{});
                // printOutputList(collection_sets.vertical);
                // std.debug.print(" ] \n--------", .{});

                // self.printTable();

                var last_item = self.table.getLast();
                try last_item.append(try self.getValidCombinations(collection_sets));

                // self.printTable();
            } else {
                // std.debug.print("\n\nNONE", .{});
                // std.debug.print("\n--------\n\n", .{});
            }
        }
    }
}

pub fn parse(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !Output {
    const dimensions = tokens.items.len;
    var parser = Parser{
        .allocator = allocator,
        .table = std.ArrayList(std.ArrayList(Output)).init(allocator),
        .tokens = tokens,
        .rules = rules,
        .dimensions = dimensions,
    };

    try parser.generateTable();

    parser.printTable();

    return parser.table.getLast().getLast();
}

fn printTable(self: *Parser) void {
    // std.debug.print("\n\n", .{});
    // for (self.table) |item| {
    //     std.debug.print("{s} || ", .{item.non_terminals.items});
    // }

    std.debug.print("\n\n", .{});

    for (0..self.dimensions) |row_index| {
        std.debug.print("\n", .{});
        for (0..self.dimensions) |col_index| {
            if (row_index <= col_index) {
                std.debug.print("{s} || ", .{
                    // row_index,
                    // col_index,
                    // triangularTableIndex(col_index, row_index),
                    self.table.items[row_index].items[col_index].non_terminals.items,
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
