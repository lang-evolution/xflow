const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");
const NormalizeRules = @import("./NormalizeRules.zig");
const StructGen = @import("./StructGen.zig");
const Flattener = @import("./Flattener.zig");

allocator: std.mem.Allocator,
table: []std.ArrayList(Output),
tokens: std.ArrayList(Token),
rules: []const Rule,
dimensions: usize,

const Parser = @This();

pub fn LOC(comptime T: type) type {
    return struct {
        value: T,
        location: Location = Location.zero,
    };
}

pub const Failure = struct {
    expected: []const Symbol,
    found: Token,
};

pub const Output = struct {
    result: []const u8,
    token: ?Token = null,
    inner_left: ?*Output = null,
    inner_right: ?*Output = null,
    failure: ?Failure = null,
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

// https://www.geeksforgeeks.org/cyk-algorithm-for-context-free-grammar/
fn generateTable(self: *Parser) !void {
    for (0..self.table.len) |table_index| {
        self.table[table_index] = std.ArrayList(Output).init(self.allocator);
    }

    for (self.tokens.items, 0..) |token, token_index| {
        for (self.rules) |rule| {
            if (rule.params.len == 1) {
                switch (rule.params[0]) {
                    .terminal => |variant| {
                        if (variant == token.variant) {
                            try self.table[triangularTableIndex(self.dimensions, token_index, token_index)].append(.{
                                .result = rule.head,
                                .token = token,
                            });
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

                                        var left_output: ?Output = null;
                                        var right_output: ?Output = null;

                                        const i_k = self.table[triangularTableIndex(self.dimensions, act_i, act_k)];

                                        for (i_k.items) |left_nt_existing| {
                                            if (std.mem.eql(u8, left_nt_existing.result, left_nt)) {
                                                left_output = left_nt_existing;
                                                break;
                                            }
                                        }

                                        const k_j = self.table[triangularTableIndex(self.dimensions, act_k + 1, act_j)];
                                        for (k_j.items) |right_nt_existing| {
                                            if (std.mem.eql(u8, right_nt_existing.result, right_nt)) {
                                                right_output = right_nt_existing;
                                                break;
                                            }
                                        }

                                        if (left_output) |left_output_inner| {
                                            if (right_output) |right_output_inner| {
                                                const dupe_left_output = try self.allocator.dupe(Output, &.{left_output_inner});
                                                const dupe_left_output_ptr: ?*Output = &dupe_left_output[0];

                                                const dupe_right_output = try self.allocator.dupe(Output, &.{right_output_inner});
                                                const dupe_right_output_ptr: ?*Output = &dupe_right_output[0];

                                                try self.table[triangularTableIndex(self.dimensions, act_i, act_j)].append(.{
                                                    .result = rule.head,
                                                    .inner_left = dupe_left_output_ptr,
                                                    .inner_right = dupe_right_output_ptr,
                                                });
                                            }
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
pub fn parseLeaky(allocator: std.mem.Allocator, comptime rules: []const Rule, tokens: std.ArrayList(Token)) !std.ArrayList(Output) {
    const dimensions = tokens.items.len;
    var parser = Parser{
        .allocator = allocator,
        .table = try allocator.alloc(std.ArrayList(Output), triangularTableSize(dimensions)),
        .tokens = tokens,
        .rules = rules,
        .dimensions = dimensions,
    };

    try parser.generateTable();

    // parser.printTable();

    return parser.table[triangularTableIndex(dimensions, 0, dimensions - 1)];
}

fn printTable(self: *Parser) void {
    for (0..self.dimensions) |row_index| {
        std.debug.print("\n", .{});
        for (0..self.dimensions) |col_index| {
            if (row_index <= col_index) {
                for (self.table[triangularTableIndex(self.dimensions, row_index, col_index)].items) |item| {
                    std.debug.print("{s} || ", .{item.result});
                }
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

test "convert" {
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

    const actual = (try parseLeaky(allocator, rules, tokens));
    _ = actual;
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

    const actual = (try parseLeaky(allocator, rules, tokens)).items;
    _ = actual;
    // try testing.expectEqual("five", actual[0]);
}

const Attribute = LOC(struct {
    name: LOC([]const u8),
    ty: LOC([]const u8),
});

const Other = LOC(struct {
    name: LOC([]const u8),
});

const Relation = LOC(struct {
    name: LOC([]const u8),
    attributes: LOC([]const Attribute),
    others: LOC([]const Other),
    final: LOC([]const u8),
});

fn printRelation(relation: Relation) void {
    std.debug.print("\n\nREL: {s}", .{ relation.value.name.value });
    for (relation.value.attributes.value) |attribute| {
        std.debug.print("\nATTR - {s} - {s}", .{ attribute.value.name.value, attribute.value.ty.value });
    }
    for (relation.value.others.value) |other| {
        std.debug.print("\nOTHER - {s}", .{ other.value.name.value });
    }
    std.debug.print("\nFINAL: {s}", .{ relation.value.final.value });

    std.debug.print("\n\n", .{});
}

test "relation" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    const normalize_result: NormalizeRules.NormalizeResult = comptime NormalizeRules.normalize(Rule.toRules(.{
        .{ "start", .{"relation"} },
        // TODO
        // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, V.IDENTIFIER,, "attributes", V.RIGHT_BRACE, V.EOF } },
        .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", "others", "others", V.RIGHT_BRACE, "final", V.EOF } },
        .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        .{ "attributes", .{"attribute"} },
        .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
        .{ "others", .{ V.IDENTIFIER } },
        .{ "final", .{ V.IDENTIFIER } },
    }));

    const rules = normalize_result.rules;

    Rule.printRules(rules);

    NormalizeRules.printOriginalNonTerminals(normalize_result.original_non_terminals);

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
    
    // Others 0
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "other_value0" });
    // Others 1
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "other_value1" });

    // // Relation continued
    try tokens.append(.{ .variant = V.RIGHT_BRACE });

    // Final
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "final" });
    
    try tokens.append(.{ .variant = V.EOF });

    const actual = (try parseLeaky(allocator, rules, tokens)).items[0];
    const flat = try Flattener.flattenOutput(allocator, actual);
    Flattener.printFlattenedOutput(flat);
    
    // const relation = try StructGen.structGen(Relation, allocator, actual);
    // printRelation(relation);
}
