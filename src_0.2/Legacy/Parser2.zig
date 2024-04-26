const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Location = @import("./Location.zig");
const mecha = @import("mecha");
const AtomicOrder = @import("std").builtin.AtomicOrder;

alloc: std.mem.Allocator,
tokens: std.ArrayList(Token),
offset: u64 = 0,

const Parser = @This();

pub fn LOC(comptime T: type) type {
    return struct {
        value: T,
        location: Location = Location.zero,
    };
}

const Relation = LOC(struct {
    head_name: LOC([]const u8),
    head_attributes: LOC([]const Attribute),
});

const Attribute = LOC(struct {
    name: LOC([]const u8),
    ty: LOC([]const u8),
});

pub const Failure = struct {
    expected: []const Symbol,
    found: Token,
};

pub fn Result(comptime T: type) type {
    return union(enum) {
        success: T,
        failure: Failure,
    };
}

const RULES0: []Rule = Rule.to_rules(.{
    // .{ "start", .{"relation"} },
    // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
    // .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
    // .{ "attributes", .{"attribute"} },
    // .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },

    .{ "start", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
});

const RelationSA = LOC(struct {
    head_name: LOC([]const u8),
    attribute: Attribute,
});

const RelationComplex = LOC(struct {
    head_name: LOC([]const u8),
    attribute: ?*AttributeComplex = null,
});

fn print_relation_complex(rel: RelationComplex) void {
    std.debug.print("\nREL - {s}\n", .{rel.value.head_name.value});
    if (rel.value.attribute) |attr| {
        print_attribute_complex(attr.*);
    }
}

const AttributeComplex = LOC(struct {
    name: LOC([]const u8),
    ty: LOC([]const u8),
    next_attribute: ?*AttributeComplex = null,
});

fn print_attribute_complex(attr: AttributeComplex) void {
    std.debug.print("    ATTR - {s} - {s}\n", .{ attr.value.name.value, attr.value.ty.value });
    if (attr.value.next_attribute) |inner_attr| {
        print_attribute_complex(inner_attr.*);
    }
}

const RULES1: []Rule = Rule.to_rules(.{
    .{ "start", .{"relation"} },
    .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attribute", V.RIGHT_BRACE } },
    .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
});

const RULES2: []Rule = Rule.to_rules(.{
    .{ "start", .{"relation"} },
    .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
    .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    .{ "attributes", .{"attribute"} },
    .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },


    // .{ "start", .{"relation"} },
    // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
    // .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
    // // .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    // .{ "attributes", .{"attribute"} },
});

fn field_names(comptime T: type) []const []const u8 {
    const value_type_info = @typeInfo(T);
    const fields = comptime value_type_info.Struct.fields;

    var names: [fields.len][]const u8 = undefined;
    comptime {
        for (fields, 0..) |field, field_index| {
            names[field_index] = field.name;
        }
    }

    return &names;
}

fn skip_empty_symbols(comptime params: []Symbol, comptime index: usize) ?usize {
    var not_skipped = -1;
    for (0..index + 1) |param_index| {
        switch (params[param_index]) {
            .terminal => |variant| {
                if (Token.has_lexeme(variant)) {
                    not_skipped += 1;
                }
            },
            else => {
                not_skipped += 1;
            },
        }
    }

    if (not_skipped >= 0) {
        return not_skipped;
    } else {
        return null;
    }
}

fn find_rules(rules: []const Rule, name: []const u8) []const Rule {
    var matching_rules: [rules.len]Rule = undefined;
    var matching_rule_index = 0;

    for (rules) |rule| {
        if (std.mem.eql(u8, rule.head, name)) {
            matching_rules[matching_rule_index] = rule;
            matching_rule_index += 1;
        }
    }

    return matching_rules[0..matching_rule_index];
}

fn loc_inner_value_type(comptime T: type) type {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            return str.fields[0].type;
        },
        // .Optional => |op| {
        //     const child = @typeInfo(op.child).Pointer.child;
        //     return loc_inner_value_type(child);
        //     // return op.child;
        // },
        else => @compileError("loc_inner_value_type does not support non struct types"),
    }
}

fn is_op_pointer(comptime T: type) bool {
    switch (@typeInfo(T)) {
        .Struct => return false,
        .Optional => return true,
        else => unreachable,
    }
}

fn op_pointer_inner(comptime T: type) type {
    switch (@typeInfo(T)) {
        .Optional => |op| {
            const child = @typeInfo(op.child).Pointer.child;
            return loc_inner_value_type(child);
        },
        else => @compileError("op_pointer_inner requires an optional pointer"),
    }
}

fn parse_rule(self: *Parser, comptime T: type, comptime rule: Rule, comptime rules: []const Rule) !Result(T) {
    const value_type = loc_inner_value_type(T);

    const value_type_info = @typeInfo(value_type);

    const fields = comptime value_type_info.Struct.fields;

    var value = try self.alloc.create(value_type);

    inline for (fields) |field| {
        if (comptime is_op_pointer(field.type)) {
            @field(value, field.name) = null;
        }
    }

    var start_location: Location = Location.zero;
    var inner_offset: usize = 0;

    while (true) {
        inline for (0..rule.params.len) |param_index| {
            if (param_index == inner_offset) {
                const token = self.tokens.items[self.offset];
                const param = comptime rule.params[param_index];
                const field = comptime fields[skip_empty_symbols(rule.params, param_index) orelse 0];
                const field_name = comptime field.name;
                const field_type = comptime field.type;

                if (inner_offset == 0) {
                    start_location = token.location;
                }
                const range = Location.range(start_location, token.location);

                // std.debug.print("\nFIELD {s} - {} {}\n", .{ field_name, field_type, param });
                std.debug.print("\nVALUE {} -- offset: {} -- token {}\n", .{value_type, self.offset, token.variant});

                switch (param) {
                    .terminal => |variant| {
                        if (token.variant != variant) {
                            std.debug.print("\nVALUE {} -- offset: {} -- got: {} - expected: {}\n", .{ value_type, self.offset, token.variant, variant });
                            return .{ .failure = .{ .expected = &.{.{ .terminal = variant }}, .found = token } };
                        } else {
                            if (Token.has_lexeme(variant)) {
                                if (token.lexeme) |inner_lexeme| {
                                    // to prevent compile time error of loop indices we would never actually run
                                    if (field_type == LOC([]const u8)) {
                                        @field(value, field_name) = .{
                                            .value = inner_lexeme,
                                            .location = token.location,
                                        };
                                    }
                                }
                            }
                        }
                    },
                    .non_terminal => |non_terminal| {
                        var last_failure: ?Failure = null;

                        var rule_succeeded = false;

                        const original_offset = self.offset;

                        std.debug.print("\nSTART-NT {s}\n", .{non_terminal});

                        inline for (comptime find_rules(rules, non_terminal)) |inner_rule| {
                            if (comptime rule.params.len == 1) {
                                const inner_value = try self.parse_rule(LOC(value_type), inner_rule, rules);
                                switch (inner_value) {
                                    .success => |result| {
                                        std.debug.print("\nEND-NT {s} -- succ {}\n", .{non_terminal, true});
                                        return .{ .success = .{ .value = result.value, .location = range } };
                                    },
                                    .failure => |fail| {
                                        self.offset = original_offset;
                                        std.debug.print("\nEND-NT {s} -- succ {}\n", .{non_terminal, false});
                                        return .{ .failure = .{ .expected = fail.expected, .found = fail.found } };
                                    },
                                }
                            } else if (field_type != LOC([]const u8)) {
                                if (comptime is_op_pointer(field_type)) {

                                    const ptr_type = comptime LOC(op_pointer_inner(field_type));
                                    const inner_value = try self.parse_rule(ptr_type, inner_rule, rules);

                                    switch (inner_value) {
                                        .success => |result| {
                                            const dup = try self.alloc.dupe(ptr_type, &.{result});
                                            const value_ptr: ?*ptr_type = @constCast(&dup[0]);
                                            
                                            rule_succeeded = true;
                                            
                                            @field(value, field_name) = value_ptr;
                                            break;
                                        },
                                        .failure => |fail| {
                                            self.offset = original_offset;
                                            last_failure = fail;
                                        },
                                    }
                                } else {
                                    const inner_value = try self.parse_rule(field_type, inner_rule, rules);
                                    switch (inner_value) {
                                        .success => |result| {
                                            rule_succeeded = true;
                                            @field(value, field_name) = result;
                                            break;
                                        },
                                        .failure => |fail| {
                                            self.offset = original_offset;
                                            last_failure = fail;
                                        },
                                    }
                                }
                            }
                        }

                        std.debug.print("\nEND-NT {s} -- succ {}\n", .{non_terminal, rule_succeeded});
                        
                        if (!rule_succeeded) {
                            if (last_failure) |fail| {
                                return .{ .failure = .{ .expected = fail.expected, .found = fail.found } };
                            }
                        }
                    },
                }

                if (inner_offset + 1 >= rule.params.len) {
                    return .{ .success = .{ .value = value.*, .location = range } };
                }
            }
        }

        inner_offset += 1;
        self.offset += 1;
    }

    // We can never run out of tokens because instead we hit the wrong token 'EOF'
    // We can never run out of rules because if we finish all the rules we are done and successful
    unreachable;
}

pub fn parse(comptime T: type, comptime rules: []const Rule, alloc: std.mem.Allocator, tokens: std.ArrayList(Token)) !Result(T) {
    var parser = Parser{ .tokens = tokens, .alloc = alloc };

    const result = parser.parse_rule(T, rules[0], rules);

    return result;
}

test "Failed parsing - encountered wrong token" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "dude" });
    try tokens.append(.{ .variant = V.EOF });

    const expected: Result(Attribute) = .{ .failure = .{ .expected = &.{.{ .terminal = V.IDENTIFIER }}, .found = tokens.items[0] } };

    const actual = try parse(Attribute, RULES0, alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}

test "Successful parsing" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "hello" });
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "dude" });
    try tokens.append(.{ .variant = V.EOF });

    const attribute = Attribute{
        .value = .{
            .name = .{ .value = "hello" },
            .ty = .{ .value = "dude" },
        },
    };

    const expected: Result(Attribute) = .{ .success = attribute };

    const actual = try parse(Attribute, RULES0, alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}

test "Relation Single Attribute" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);

    // RelationSingleAtt
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "rel0",
        .location = Location.zero,
    });
    try tokens.append(.{
        .variant = V.LEFT_BRACE,
        .location = Location.zero,
    });

    // Attribute
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "attr_name",
        .location = Location.zero,
    });
    try tokens.append(.{
        .variant = V.COLON,
        .location = Location.zero,
    });
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "attr_type",
        .location = Location.zero,
    });

    // RelationSingleAtt continued
    try tokens.append(.{
        .variant = V.RIGHT_BRACE,
        .location = Location.zero,
    });
    try tokens.append(.{
        .variant = V.EOF,
        .location = Location.zero,
    });

    const relation_single_attr = RelationSA{
        .value = .{
            .head_name = .{ .value = "rel0" },
            .attribute = Attribute{
                .value = .{
                    .name = .{ .value = "attr_name" },
                    .ty = .{ .value = "attr_type" },
                },
            },
        },
    };

    const expected: Result(RelationSA) = .{ .success = relation_single_attr };

    const actual = try parse(RelationSA, RULES1, alloc, tokens);
    try testing.expectEqualDeep(expected, actual);
}

test "Relation Complex" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(alloc);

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

    // const attribute1 = &AttributeComplex{
    //     .value = .{
    //         .name = .{ .value = "attr1_name" },
    //         .ty = .{ .value = "attr1_type" },
    //         // .next_attribute = null,
    //     },
    // };

    // const attribute0 = &AttributeComplex{
    //     .value = .{
    //         .name = .{ .value = "attr0_name" },
    //         .ty = .{ .value = "attr0_type" },
    //         // .next_attribute = @constCast(attribute1),
    //     },
    // };

    // const relation_single_attr = RelationComplex{
    //     .value = .{
    //         .head_name = .{ .value = "rel0" },
    //         .attribute = @constCast(attribute0),
    //     },
    // };

    // const expected: Result(RelationComplex) = .{ .success = relation_single_attr };

    const actual = try parse(RelationComplex, RULES2, alloc, tokens);

    // print_relation_complex(expected.success);
    print_relation_complex(actual.success);

    // try testing.expectEqualDeep(expected, actual);
}
