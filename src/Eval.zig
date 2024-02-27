const std = @import("std");
const testing = std.testing;
const Location = @import("./Location.zig");
const rule = @import("./Syntax/rule.zig");
const Syntax = @import("./Syntax.zig");
const Scanner = @import("./Scanner.zig");
const Parser = @import("./Parser.zig");
const pretty = @import("pretty");
const Lean = @import("./Lean.zig");
const Terminal = Parser.Terminal;
const Token = @import("./Token.zig");
const V = Token.Variant;
const LOC = Location.LOC;

const Eval = @This();

// Instead of always comparing strings we enhance performance
// by storing all names as hashes to we can super-efficiently compare u64's
// instead of strings

const Hash = struct {
    hash_out: u64,
    // original: []const u8,
};

pub const Value = union(enum) {
    session: u64,
    id: u64,
    string: []const u8,
};

pub const Field = struct {
    name: Hash,
    value: Value,
};

pub const Fact = struct {
    name: Hash,
    fields: std.ArrayList(Field),
};

pub const Derived = struct {
    name: Hash,
    fields: std.ArrayList(Field),
};

pub const DeriveFailure = union(enum) {
    invalid_type: struct {
        expected_type: []const u8,
        actual_type: []const u8,
    },
};

pub const DeriveResult = union(enum) {
    success: std.ArrayList(Derived),
    failure: LOC(DeriveFailure),
};

alloc: std.mem.Allocator,
rules: std.ArrayList(rule.Rule),
facts: std.ArrayList(Fact),

pub fn addFact(self: *Eval, fact: Fact) void {
    _ = self.facts.append(fact) catch unreachable;
}

pub fn fieldValueType(value: Value) []const u8 {
    return switch (value) {
        .session => "Session",
        .id => "Id",
        .string => "String",
    };
}

pub fn derive(self: *Eval) DeriveResult {
    const derived = std.ArrayList(Derived).init(self.alloc);

    for (self.rules.items) |inner_rule| {
        const head = inner_rule.loc_value.head;
        const name = head.loc_value.name;

        const head_name_hash = hash(name.loc_value.term_value.?);
        _ = head_name_hash;

        const attributes = Lean.flatten(self.alloc, Terminal(V.IDENTIFIER), head.loc_value.attributes);
        for (attributes.items) |attribute| {
            const attribute_name_hash = hash(attribute.loc_value.term_value.?);
            _ = attribute_name_hash;
            // _ = pretty.print(self.alloc, attribute_name_hash, .{}) catch unreachable;
        }

        const body = Lean.flatten(self.alloc, rule.BodyClause, inner_rule.loc_value.body);
        for (body.items) |body_clause| {
            const body_clause_name_hash = hash(body_clause.loc_value.name.loc_value.term_value.?);

            for (self.facts.items) |fact| {
                if (fact.name.hash_out == body_clause_name_hash.hash_out) {
                    const body_attributes = Lean.flatten(self.alloc, rule.BodyAttribute, body_clause.loc_value.attributes);

                    for (fact.fields.items, body_attributes.items) |field, body_attribute| {
                        const body_attribute_type = body_attribute.loc_value.ty.loc_value.term_value.?;
                        const field_value_type = fieldValueType(field.value);

                        if (!std.mem.eql(u8, body_attribute_type, field_value_type)) {
                            return .{
                                .failure = .{
                                    .loc_value = .{
                                        .invalid_type = .{
                                            .actual_type = field_value_type,
                                            .expected_type = body_attribute_type,
                                        },
                                    },
                                    .location = body_attribute.loc_value.ty.location,
                                },
                            };
                        }
                    }

                    // for (body_attributes.items) |body_attribute| {
                    //     const body_attribute_name_hash = hash(body_attribute.loc_value.name.loc_value.term_value.?);
                    //     _ = body_attribute_name_hash;
                    //     const body_attribute_type = body_attribute.loc_value.ty.loc_value.term_value.?;

                    //     // for (self.facts.items) |fact| {
                    //     //     if (fact.name.hash_out == body_attribute_name_hash.hash_out) {
                    //     //         for (fact.fields.items) |field| {

                    //     //         }
                    //     //     }
                    //     // }

                    //     _ = pretty.print(self.alloc, body_attribute_type, .{}) catch unreachable;
                    // }
                    _ = pretty.print(self.alloc, body_clause.loc_value.name.loc_value.term_value.?, .{}) catch unreachable;
                }
            }
            // _ = pretty.print(self.alloc, body_clause.loc_value.name.loc_value.term_value.?, .{}) catch unreachable;
        }

        // _ = pretty.print(self.alloc, body, .{}) catch unreachable;
    }

    return .{ .success = derived };
}

pub fn init(alloc: std.mem.Allocator, file: Syntax.XFlowFile) Eval {
    var rules = std.ArrayList(rule.Rule).init(alloc);
    for (file.loc_value.definitions.loc_value) |definition| {
        switch (definition.loc_value) {
            .rule => |inner_rule| {
                _ = rules.append(inner_rule) catch unreachable;
            },
            else => {},
        }
    }

    return Eval{
        .alloc = alloc,
        .rules = rules,
        .facts = std.ArrayList(Fact).init(alloc),
    };
}

fn hash(src: []const u8) Hash {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    sip_hash.update(src);
    const hash_out: u64 = sip_hash.finalInt();
    return Hash{
        .hash_out = hash_out,
        // .original = src,
    };
}

test "hash" {
    try testing.expectEqual(hash("asdf").hash_out, 14566008130134881732);
    try testing.expectEqualDeep(hash("something").hash_out, 5765773755774654586);
}

test "Invalid Type" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    var post_id_fields = std.ArrayList(Field).init(alloc);
    try post_id_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_id_fields.append(.{ .name = hash("id"), .value = .{ .session = 1 } }); // wrong! session should be id

    var eval = init(alloc, xflow_file);
    eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields });

    var actual_derived_error = eval.derive();
    actual_derived_error.failure.location = Location.zero;

    const expected_derived_error = DeriveResult{
        .failure = .{
            .loc_value = .{
                .invalid_type = .{
                    .expected_type = "Id",
                    .actual_type = "Session",
                },
            },
        },
    };

    try testing.expectEqualDeep(expected_derived_error, actual_derived_error);
}

test "Deriving Facts" {
    // var arena = std.heap.ArenaAllocator.init(testing.allocator);
    // const alloc = arena.allocator();
    // defer arena.deinit();

    // const rule_src = @embedFile("./parser_examples/forms.xfl");

    // const scan = Scanner.init(alloc, rule_src);
    // const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    // var post_id_fields = std.ArrayList(Field).init(alloc);
    // try post_id_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    // try post_id_fields.append(.{ .name = hash("id"), .value = .{ .id = 1 } });

    // var post_name_fields = std.ArrayList(Field).init(alloc);
    // try post_name_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    // try post_name_fields.append(.{ .name = hash("name"), .value = .{ .string = "Post1" } });

    // var post_body_fields = std.ArrayList(Field).init(alloc);
    // try post_body_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    // try post_body_fields.append(.{ .name = hash("body"), .value = .{ .string = "some interesting info" } });

    // var eval = init(alloc, xflow_file);
    // eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields });
    // eval.addFact(.{ .name = hash("PostName"), .fields = post_name_fields });
    // eval.addFact(.{ .name = hash("PostBody"), .fields = post_body_fields });

    // var post_form_fields = std.ArrayList(Field).init(alloc);
    // try post_form_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    // try post_form_fields.append(.{ .name = hash("id"), .value = .{ .id = 1 } });
    // try post_form_fields.append(.{ .name = hash("name"), .value = .{ .string = "Post1" } });
    // try post_form_fields.append(.{ .name = hash("body"), .value = .{ .string = "some interesting info" } });

    // var expected_derived = std.ArrayList(Derived).init(alloc);
    // try expected_derived.append(.{ .name = hash("PostForm"), .fields = post_form_fields });

    // const actual_derived = eval.derive().success;

    // _ = actual_derived;

    // // try testing.expectEqualDeep(expected_derived, actual_derived);
}
