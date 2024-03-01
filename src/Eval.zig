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
scanned_bindings: std.AutoHashMap(u64, void),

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

pub const ScannedBindings = struct {
    head_name: Hash,
    bindings: []?Value,
};

fn scannedBindingsHash(scanned_bindings: ScannedBindings) u64 {
    var hasher = std.hash.Wyhash.init(0);
    std.hash.autoHashStrat(&hasher, scanned_bindings, .Deep);
    return hasher.final();
}

fn match(self: *Eval, bindings: []?Value, head_name: Hash, head_attributes: std.ArrayList(Hash), body_clauses: std.ArrayList(Hash)) std.ArrayList(Derived) {
    var derived = std.ArrayList(Derived).init(self.alloc);

    // All head attributes have been bound. We found a derivation!

    var all_bindings_used = true;
    for (bindings) |binding| {
        if (binding == null) {
            all_bindings_used = false;
            break;
        }
    }

    if (all_bindings_used) {
        var fields = std.ArrayList(Field).init(self.alloc);
        for (bindings, head_attributes.items) |binding, head_attribute| {
            _ = fields.append(.{
                .name = head_attribute,
                .value = binding.?,
            }) catch unreachable;
        }
        _ = derived.append(.{
            .name = head_name,
            .fields = fields,
        }) catch unreachable;
        return derived;
    }

    for (self.facts.items) |fact| {
        for (body_clauses.items) |body_clause_name| {
            if (fact.name.hash_out == body_clause_name.hash_out) {
                var all_bindings_match = true;

                // Check that all preexisting bindings match

                for (bindings, 0..) |binding, binding_index| {
                    if (binding) |inner_binding| {
                        for (fact.fields.items) |field| {
                            if (field.name.hash_out == head_attributes.items[binding_index].hash_out) {
                                if (@intFromEnum(field.value) != @intFromEnum(inner_binding)) {
                                    // TODO make more expressive error message
                                    std.debug.print("Fields with same name but differing types detected", .{});
                                }

                                if (!std.meta.eql(field.value, inner_binding)) {
                                    all_bindings_match = false;
                                    break;
                                }
                            }
                        }
                    }
                }

                // Find the next available binding

                if (all_bindings_match) {
                    var copied_bindings = self.alloc.dupe(?Value, bindings) catch unreachable;
                    var bound_items = false;
                    for (fact.fields.items) |field| {
                        for (bindings, 0..) |binding, binding_index| {
                            if (binding) |_| {} else {
                                if (field.name.hash_out == head_attributes.items[binding_index].hash_out) {
                                    bound_items = true;
                                    copied_bindings[binding_index] = field.value;
                                }
                            }
                        }
                    }

                    const scanned_bindings = ScannedBindings{
                        .head_name = head_name,
                        .bindings = copied_bindings,
                    };

                    const scanned_bindings_hash = scannedBindingsHash(scanned_bindings);

                    if (!self.scanned_bindings.contains(scanned_bindings_hash)) {
                        _ = self.scanned_bindings.put(scanned_bindings_hash, {}) catch unreachable;

                        // std.debug.print("bound items -- {any}\n", .{copied_bindings});

                        if (bound_items) {
                            _ = derived.appendSlice(self.match(copied_bindings, head_name, head_attributes, body_clauses).items) catch unreachable;
                        }
                    }
                }
            }
        }
    }

    return derived;
}

pub fn derive(self: *Eval) DeriveResult {
    self.scanned_bindings = std.AutoHashMap(u64, void).init(self.alloc);

    var derived = std.ArrayList(Derived).init(self.alloc);

    for (self.rules.items) |inner_rule| {
        const head = inner_rule.loc_value.head;
        const name = head.loc_value.name;

        const head_name_hash = hash(name.loc_value.term_value.?);

        const attributes = Lean.flatten(self.alloc, Terminal(V.IDENTIFIER), head.loc_value.attributes);
        var head_attribute_hashes = std.ArrayList(Hash).init(self.alloc);
        for (attributes.items) |attribute| {
            const attribute_name_hash = hash(attribute.loc_value.term_value.?);
            _ = head_attribute_hashes.append(attribute_name_hash) catch unreachable;
            // _ = pretty.print(self.alloc, attribute_name_hash, .{}) catch unreachable;
        }

        const body = Lean.flatten(self.alloc, rule.BodyClause, inner_rule.loc_value.body);
        var body_clause_hashes = std.ArrayList(Hash).init(self.alloc);
        for (body.items) |body_clause| {
            const body_clause_name_hash = hash(body_clause.loc_value.name.loc_value.term_value.?);
            _ = body_clause_hashes.append(body_clause_name_hash) catch unreachable;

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

                    // _ = pretty.print(self.alloc, body_clause.loc_value.name.loc_value.term_value.?, .{}) catch unreachable;
                }
            }
        }

        const bindings = self.alloc.alloc(?Value, head_attribute_hashes.items.len) catch {
            unreachable;
        };
        for (0..bindings.len) |binding_index| {
            bindings[binding_index] = null;
        }
        _ = derived.appendSlice(self.match(bindings, head_name_hash, head_attribute_hashes, body_clause_hashes).items) catch unreachable;
    }

    return .{ .success = derived };
}

pub fn init(alloc: std.mem.Allocator, file: Syntax.XFlowFile) Eval {

    
    var rules = std.ArrayList(rule.Rule).init(alloc);
    for (file.loc_value.definitions.loc_value) |definition| {
        switch (definition.loc_value) {
            .rule => |inner_rule| {
                _ = rules.append(inner_rule) catch unreachable;
                const inner_lean_rule = lean_rule.fromSyntax(alloc, inner_rule);
                _ = inner_lean_rule;
            },
            else => {},
        }
    }

    return Eval{
        .alloc = alloc,
        .rules = rules,
        .facts = std.ArrayList(Fact).init(alloc),
        // We reinitialize these every time derive is called
        .scanned_bindings = undefined,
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
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    var post_id_fields = std.ArrayList(Field).init(alloc);
    try post_id_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_id_fields.append(.{ .name = hash("id"), .value = .{ .id = 1 } });

    // Decoy fields - should be ignored
    var post_id_fields_decoy = std.ArrayList(Field).init(alloc);
    try post_id_fields_decoy.append(.{ .name = hash("session"), .value = .{ .session = 9999999 } });
    try post_id_fields_decoy.append(.{ .name = hash("id"), .value = .{ .id = 1 } });

    var post_name_fields = std.ArrayList(Field).init(alloc);
    try post_name_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_name_fields.append(.{ .name = hash("name"), .value = .{ .string = "Post1" } });

    var post_body_fields = std.ArrayList(Field).init(alloc);
    try post_body_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_body_fields.append(.{ .name = hash("body"), .value = .{ .string = "some interesting info" } });

    var eval = init(alloc, xflow_file);
    eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields });
    eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields_decoy });
    eval.addFact(.{ .name = hash("PostName"), .fields = post_name_fields });
    eval.addFact(.{ .name = hash("PostBody"), .fields = post_body_fields });

    var post_form_fields = std.ArrayList(Field).init(alloc);
    try post_form_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_form_fields.append(.{ .name = hash("id"), .value = .{ .id = 1 } });
    try post_form_fields.append(.{ .name = hash("name"), .value = .{ .string = "Post1" } });
    try post_form_fields.append(.{ .name = hash("body"), .value = .{ .string = "some interesting info" } });

    var expected_derived = std.ArrayList(Derived).init(alloc);
    try expected_derived.append(.{ .name = hash("PostForm"), .fields = post_form_fields });

    const actual_derived = eval.derive().success;

    // _ = actual_derived;

    // _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;

    try testing.expectEqualDeep(expected_derived, actual_derived);
}
