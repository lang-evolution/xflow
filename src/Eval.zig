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
const lean_rule = @import("./Lean/rule.zig");

const Eval = @This();

const max_binding_fields = 64;
const max_bindings = 1024;
const max_derivations = 1024 * 64;
const max_scanned_bindings = 1024 * 64;
// 16 million facts for now
const max_facts = 1000 * 1000 * 16;

rules: std.ArrayList(rule.Rule),
facts: []Term,
facts_used: usize = 0,
hashed_rules: std.ArrayList(HashedRule),
derivations: []Term,
derivations_used: usize = 0,
bindings: [][]Binding,
bindings_used: usize = 0,
scanned_bindings: []u64,
scanned_bindings_used: usize = 0,

// Instead of always comparing strings we enhance performance
// by storing all names as hashes to we can super-efficiently compare u64's
// instead of strings

const Hash = struct {
    hash_out: u64,
};

const Binding = struct {
    used: bool,
    matched: bool,
    value: Value,
};

pub const Value = union(enum) {
    session: u64,
    id: u64,
    string: []const u8,
};

pub const Term = struct {
    field: Hash,
    rule: Hash,
    value: Value,
};

// pub const Field = struct {
//     name: Hash,
//     value: Value,
// };

// pub const Fact = struct {
//     name: Hash,
//     fields: std.ArrayList(Field),
// };

// pub const Derived = struct {
//     name: Hash,
//     fields: std.ArrayList(Field),
// };

pub const DeriveFailure = union(enum) {
    invalid_type: struct {
        expected_type: []const u8,
        actual_type: []const u8,
    },
};

pub const DeriveResult = union(enum) {
    success: []Term,
    failure: LOC(DeriveFailure),
};

pub fn addFact(self: *Eval, fact: Term) void {
    self.facts[self.facts_used] = fact;
    self.facts_used += 1;
}

pub fn fieldValueType(value: Value) []const u8 {
    return switch (value) {
        .session => "Session",
        .id => "Id",
        .string => "String",
    };
}

pub const ScannedBindings = struct {
    head_name: Hash,
    bindings: []Binding,
};

fn scannedBindingsHash(scanned_bindings: ScannedBindings) u64 {
    var hasher = std.hash.Wyhash.init(0);
    std.hash.autoHashStrat(&hasher, scanned_bindings, .Deep);
    return hasher.final();
}

fn match(self: *Eval, binding_index: usize, head_name: Hash, head_attributes: []Hash, body_clauses: []Hash) void {
    // All head attributes have been bound. We found a derivation!

    const bindings = self.bindings[binding_index];
    {
        var all_bindings_used = true;
        var at_least_one_binding = false;
        for (bindings) |binding| {
            if (!binding.used) {
                break;
            } else {
                at_least_one_binding = true;
            }

            if (!binding.matched) {
                all_bindings_used = false;
                break;
            }
        }

        if (at_least_one_binding and all_bindings_used) {
            for (bindings[0..head_attributes.len], head_attributes) |binding, head_attribute| {
                self.derivations[self.derivations_used] = .{
                    .field = head_attribute,
                    .rule = head_name,
                    .value = binding.value,
                };
                self.derivations_used += 1;
            }
            return;
        }
    }

    for (0..self.facts_used) |fact_index| {
        const fact = self.facts[fact_index];
        for (body_clauses) |body_clause_name| {
            if (fact.rule.hash_out == body_clause_name.hash_out) {
                var all_bindings_match = true;

                // Check that all preexisting bindings match

                for (bindings, 0..) |binding, inner_binding_index| {
                    if (!binding.used) {
                        break;
                    }

                    if (binding.matched) {
                        if (fact.field.hash_out == head_attributes[inner_binding_index].hash_out) {
                            if (@intFromEnum(fact.value) != @intFromEnum(binding.value)) {
                                // TODO make more expressive error message
                                std.debug.print("Fields with same name but differing types detected", .{});
                            }

                            if (!std.meta.eql(fact.value, binding.value)) {
                                all_bindings_match = false;
                                break;
                            }
                        }
                    }
                }

                // Find the next available binding

                if (all_bindings_match) {
                    const copied_bindings = self.bindings[self.bindings_used + 1];
                    var binding_count: usize = 0;
                    for (copied_bindings, 0..) |*inner_binding, inner_binding_index| {
                        if (!bindings[inner_binding_index].used) {
                            break;
                        }

                        inner_binding.* = bindings[inner_binding_index];
                        binding_count += 1;
                    }
                    self.bindings_used += 1;

                    var bound_items = false;
                    for (self.facts[0..self.facts_used]) |inner_fact| {
                        for (bindings, 0..) |binding, inner_binding_index| {
                            if (!binding.used) {
                                break;
                            }

                            if (binding.matched) {
                                if (inner_fact.field.hash_out == head_attributes[inner_binding_index].hash_out) {
                                    bound_items = true;
                                    copied_bindings[binding_index] = .{
                                        .used = true,
                                        .matched = true,
                                        .value = inner_fact.value,
                                    };
                                }
                            }
                        }
                    }

                    const scanned_bindings = ScannedBindings{
                        .head_name = head_name,
                        .bindings = copied_bindings[0..binding_count],
                    };

                    const scanned_bindings_hash = scannedBindingsHash(scanned_bindings);

                    var scanned_binding_exists = false;
                    for (self.scanned_bindings[0..self.scanned_bindings_used]) |inner_hash| {
                        if (inner_hash == scanned_bindings_hash) {
                            scanned_binding_exists = true;
                            break;
                        }
                    }

                    if (!scanned_binding_exists) {
                        self.scanned_bindings[self.scanned_bindings_used] = scanned_bindings_hash;
                        self.scanned_bindings_used += 1;

                        // std.debug.print("bound items -- {any}\n", .{copied_bindings});

                        if (bound_items) {
                            self.match(self.bindings_used, head_name, head_attributes, body_clauses);
                        }
                    }
                }
            }
        }
    }
}

pub const HashedRule = struct {
    head_name_hash: Hash,
    head_attribute_hashes: []Hash,
    body_clause_hashes: []Hash,
};

pub fn initHashedRules(allocator: std.mem.Allocator, rules: std.ArrayList(rule.Rule)) std.ArrayList(HashedRule) {
    var hashed_rules = std.ArrayList(HashedRule).init(allocator);

    for (rules.items) |inner_rule| {
        const head = inner_rule.loc_value.head;
        const name = head.loc_value.name;

        const head_name_hash = hash(name.loc_value.term_value.?);

        const attributes = Lean.flatten(allocator, Terminal(V.IDENTIFIER), head.loc_value.attributes);
        var head_attribute_hashes = std.ArrayList(Hash).init(allocator);
        for (attributes.items) |attribute| {
            const attribute_name_hash = hash(attribute.loc_value.term_value.?);
            _ = head_attribute_hashes.append(attribute_name_hash) catch unreachable;
            // _ = pretty.print(allocator, attribute_name_hash, .{}) catch unreachable;
        }

        const body = Lean.flatten(allocator, rule.BodyClause, inner_rule.loc_value.body);
        var body_clause_hashes = std.ArrayList(Hash).init(allocator);
        for (body.items) |body_clause| {
            const body_clause_name_hash = hash(body_clause.loc_value.name.loc_value.term_value.?);
            _ = body_clause_hashes.append(body_clause_name_hash) catch unreachable;
        }

        _ = hashed_rules.append(.{
            .head_name_hash = head_name_hash,
            .head_attribute_hashes = head_attribute_hashes.items,
            .body_clause_hashes = body_clause_hashes.items,
        }) catch unreachable;
    }

    return hashed_rules;
}

pub fn derive(self: *Eval) DeriveResult {
    self.scanned_bindings_used = 0;
    for (self.hashed_rules.items) |hashed_rule| {
        const bindings = self.bindings[self.bindings_used];
        for (0..hashed_rule.head_attribute_hashes.len) |binding_index| {
            bindings[binding_index] = .{
                .used = true,
                .matched = false,
                .value = undefined,
            };
        }
        self.bindings_used += 1;
        self.match(self.bindings_used, hashed_rule.head_name_hash, hashed_rule.head_attribute_hashes, hashed_rule.body_clause_hashes);
    }

    return .{ .success = self.derivations[0..self.derivations_used] };
}

pub fn init(allocator: std.mem.Allocator, file: Syntax.XFlowFile) Eval {
    var rules = std.ArrayList(rule.Rule).init(allocator);
    for (file.loc_value.definitions.loc_value) |definition| {
        switch (definition.loc_value) {
            .rule => |inner_rule| {
                _ = rules.append(inner_rule) catch unreachable;
                const inner_lean_rule = lean_rule.fromSyntax(allocator, inner_rule);
                _ = inner_lean_rule;
            },
            else => {},
        }
    }

    const facts = allocator.alloc(Term, max_facts) catch unreachable;
    const derivations = allocator.alloc(Term, max_derivations) catch unreachable;
    const bindings = allocator.alloc([]Binding, max_bindings) catch unreachable;
    for (bindings) |*binding| {
        binding.* = allocator.alloc(Binding, max_binding_fields) catch unreachable;
        @memset(binding.*, .{ .used = false, .matched = false, .value = undefined });
    }

    const scanned_bindings = allocator.alloc(u64, max_scanned_bindings) catch unreachable;

    return Eval{
        .rules = rules,
        .facts = facts,
        .derivations = derivations,
        .bindings = bindings,
        .hashed_rules = initHashedRules(allocator, rules),
        .scanned_bindings = scanned_bindings,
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

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    var eval = init(alloc, xflow_file);
    _ = eval.derive();
}

// test "Invalid Type" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const rule_src = @embedFile("./parser_examples/forms.xfl");

//     const scan = Scanner.init(alloc, rule_src);
//     const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

//     var post_id_fields = std.ArrayList(Field).init(alloc);
//     try post_id_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
//     try post_id_fields.append(.{ .name = hash("id"), .value = .{ .session = 1 } }); // wrong! session should be id

//     var eval = init(alloc, xflow_file);
//     eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields });

//     var actual_derived_error = eval.derive();
//     actual_derived_error.failure.location = Location.zero;

//     const expected_derived_error = DeriveResult{
//         .failure = .{
//             .loc_value = .{
//                 .invalid_type = .{
//                     .expected_type = "Id",
//                     .actual_type = "Session",
//                 },
//             },
//         },
//     };

//     try testing.expectEqualDeep(expected_derived_error, actual_derived_error);
// }

test "Deriving Facts" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    var eval = init(alloc, xflow_file);
    eval.addFact(.{ .rule = hash("PostId"), .field = hash("session"), .value = .{ .session = 100 } });
    eval.addFact(.{ .rule = hash("PostId"), .field = hash("id"), .value = .{ .id = 1 } });
    eval.addFact(.{ .rule = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 } });
    eval.addFact(.{ .rule = hash("PostName"), .field = hash("name"), .value = .{ .string = "Post1" } });
    eval.addFact(.{ .rule = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 } });
    eval.addFact(.{ .rule = hash("PostBody"), .field = hash("body"), .value = .{ .string = "some interesting info" } });

    const actual_derived = eval.derive().success;
    _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;
}
