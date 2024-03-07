const std = @import("std");
const testing = std.testing;
const Location = @import("./Location.zig");
const rule = @import("./Syntax/rule.zig");
const Syntax = @import("./Syntax.zig");
const Scanner = @import("./Scanner.zig");
const Parser = @import("./Parser.zig");
const pretty = @import("pretty");
const Reporter = @import("./Reporter.zig");
const Terminal = Parser.Terminal;
const Token = @import("./Token.zig");
const V = Token.Variant;
const LOC = Location.LOC;
const Preprocessor = @import("./Preprocessor.zig");
const Hash = Preprocessor.Hash;
const BodyClause = Preprocessor.BodyClause;
const BodyField = Preprocessor.BodyField;
const hash = Preprocessor.hash;
const BuiltinValue = Preprocessor.BuiltinValue;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

const Derive = @This();

// 16 thousand facts for now
const FactsDoubleSlice = DoubleSlice(Term, 1000 * 16);
const DerivationsDoubleSlice = DoubleSlice(Term, 1024 * 64);
const BindingsDoubleSlice = DoubleSlice([]Binding, 1024);
const ScannedBindingsDoubleSlice = DoubleSlice(u64, 1024 * 64);

facts: FactsDoubleSlice,
derivations: DerivationsDoubleSlice,
bindings: BindingsDoubleSlice,
scanned_bindings: ScannedBindingsDoubleSlice,
preprocessor: *Preprocessor,

const Binding = struct {
    matched: bool = false,
    value: BuiltinValue = undefined,
};

pub const Term = struct {
    field: Hash,
    rule: Hash,
    value: BuiltinValue,
};

pub const DeriveFailure = union(enum) {
    invalid_type: struct {
        expected_type: []const u8,
        actual_type: []const u8,
    },
};

pub fn addFact(self: *Derive, fact: Term) !void {
    try self.facts.append(fact);
}

pub fn fieldValueType(value: BuiltinValue) []const u8 {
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

fn match(self: *Derive, binding_index: usize, head_name: Hash, head_attributes: []Hash, body_clauses: []Hash) !void {
    const bindings = self.bindings.buffer[binding_index];
    {
        var all_bindings_used = true;
        for (bindings[0..head_attributes.len]) |binding| {
            if (!binding.matched) {
                all_bindings_used = false;
                break;
            }
        }

        // All head attributes have been bound. We found a derivation!

        if (all_bindings_used) {
            for (bindings[0..head_attributes.len], head_attributes) |binding, head_attribute| {
                try self.derivations.append(.{
                    .field = head_attribute,
                    .rule = head_name,
                    .value = binding.value,
                });
            }
            return;
        }
    }

    for (0..self.facts.used) |fact_index| {
        const fact = self.facts.buffer[fact_index];
        for (body_clauses) |body_clause_name| {
            if (fact.rule.hash_out == body_clause_name.hash_out) {
                var all_bindings_match = true;

                // Check that all preexisting bindings match

                for (bindings[0..head_attributes.len], 0..) |binding, inner_binding_index| {
                    if (binding.matched) {
                        if (fact.field.hash_out == head_attributes[inner_binding_index].hash_out) {
                            if (@intFromEnum(fact.value) != @intFromEnum(binding.value)) {
                                // TODO make more expressive error message
                                std.debug.print("Fields with same name but differing types detected\n", .{});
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
                    const copied_bindings = self.bindings.buffer[self.bindings.used + 1];
                    for (copied_bindings[0..head_attributes.len], 0..) |*inner_binding, inner_binding_index| {
                        inner_binding.* = bindings[inner_binding_index];
                    }
                    self.bindings.used += 1;

                    var bound_items = false;
                    for (0..head_attributes.len) |head_attribute_index| {
                        if (!bindings[head_attribute_index].matched) {
                            if (fact.field.hash_out == head_attributes[head_attribute_index].hash_out) {
                                bound_items = true;
                                copied_bindings[head_attribute_index] = .{
                                    .matched = true,
                                    .value = fact.value,
                                };
                            }
                        }
                    }

                    const scanned_bindings = ScannedBindings{
                        .head_name = head_name,
                        .bindings = copied_bindings[0..head_attributes.len],
                    };

                    const scanned_bindings_hash = scannedBindingsHash(scanned_bindings);

                    var scanned_binding_exists = false;
                    for (self.scanned_bindings.sliced_buffer()) |inner_hash| {
                        if (inner_hash == scanned_bindings_hash) {
                            scanned_binding_exists = true;
                            break;
                        }
                    }

                    if (!scanned_binding_exists) {
                        self.scanned_bindings.buffer[self.scanned_bindings.used] = scanned_bindings_hash;
                        self.scanned_bindings.used += 1;

                        if (bound_items) {
                            try self.match(self.bindings.used, head_name, head_attributes, body_clauses);
                        }
                    }
                }
            }
        }
    }
}

pub fn derive(self: *Derive) ![]align(1) Term {
    self.scanned_bindings.reset();
    self.derivations.reset();

    for (self.preprocessor.hashed_rules.items) |hashed_rule| {
        const bindings = try self.bindings.create();
        for (0..hashed_rule.head_attribute_hashes.len) |binding_index| {
            bindings.*[binding_index] = .{
                .matched = false,
                .value = undefined,
            };
        }
        try self.match(self.bindings.used, hashed_rule.head_name_hash, hashed_rule.head_attribute_hashes, hashed_rule.body_clause_hashes);
    }

    return self.derivations.sliced_buffer();
}

pub fn init(allocator: std.mem.Allocator, preprocessor: *Preprocessor) !Derive {
    const facts = try FactsDoubleSlice.alloc(allocator);
    const derivations = try DerivationsDoubleSlice.alloc(allocator);
    const bindings = try BindingsDoubleSlice.alloc(allocator);
    const scanned_bindings = try ScannedBindingsDoubleSlice.alloc(allocator);

    const hashed_rules = preprocessor.hashed_rules;
    var max_head_attributes: usize = 0;
    for (hashed_rules.items) |hashed_rule| {
        if (hashed_rule.head_attribute_hashes.len > max_head_attributes) {
            max_head_attributes = hashed_rule.head_attribute_hashes.len;
        }
    }

    for (bindings.buffer) |*binding| {
        binding.* = allocator.alloc(Binding, max_head_attributes) catch unreachable;
        @memset(binding.*, .{});
    }

    return Derive{
        .facts = facts,
        .derivations = derivations,
        .bindings = bindings,
        .scanned_bindings = scanned_bindings,
        .preprocessor = preprocessor,
    };
}

test "hash" {
    try testing.expectEqual(hash("asdf").hash_out, 1747203524);
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);
    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var eval = try init(alloc, preprocessor);
    _ = try eval.derive();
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

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);

    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var eval = try init(alloc, preprocessor);
    try eval.addFact(.{ .rule = hash("PostId"), .field = hash("session"), .value = .{ .session = 100 } });
    try eval.addFact(.{ .rule = hash("PostId"), .field = hash("id"), .value = .{ .id = 1 } });
    try eval.addFact(.{ .rule = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 } });
    try eval.addFact(.{ .rule = hash("PostName"), .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") } });
    try eval.addFact(.{ .rule = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 } });
    try eval.addFact(.{ .rule = hash("PostBody"), .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting info") } });

    const actual_derived = try eval.derive();
    try testing.expectEqual(4, actual_derived.len);

    // _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;
}

test "Deriving Mismatched Fields" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);

    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var eval = try init(alloc, preprocessor);
    try eval.addFact(.{ .rule = hash("Asdf"), .field = hash("session"), .value = .{ .session = 200 } });
    try eval.addFact(.{ .rule = hash("Asdf"), .field = hash("asdf"), .value = .{ .id = 11 } });
    try eval.addFact(.{ .rule = hash("Other"), .field = hash("session"), .value = .{ .session = 100 } });
    try eval.addFact(.{ .rule = hash("Other"), .field = hash("other"), .value = .{ .id = 33 } });

    const actual_derived = try eval.derive();
    // try testing.expectEqual(0, actual_derived.len);

    _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;
}
