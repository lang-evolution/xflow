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
const FactsDoubleSlice = DoubleSlice(Fact, 1000 * 16);
const DerivationsDoubleSlice = DoubleSlice(Term, 1024 * 64);
const BindingsDoubleSlice = DoubleSlice([]Binding, 1024);
const UniqueDerivationsDoubleSlice = DoubleSlice(u64, FactsDoubleSlice.max_used);

facts: FactsDoubleSlice,
derivations: DerivationsDoubleSlice,
bindings: BindingsDoubleSlice,
unique_derivations: UniqueDerivationsDoubleSlice,
preprocessor: *Preprocessor,
groups_used: u32 = 0,

const Binding = struct {
    matched: bool = false,
    fixed: bool = false,
    value: BuiltinValue = undefined,
};

pub const Term = struct {
    rule: Hash,
    field: Hash,
    value: BuiltinValue,
};

pub const Fact = struct {
    body_clause: Hash,
    field: Hash,
    value: BuiltinValue,
    group: u32,
};

pub const DeriveFailure = union(enum) {
    invalid_type: struct {
        expected_type: []const u8,
        actual_type: []const u8,
    },
};

pub fn addFact(self: *Derive, fact: Fact) !void {
    try self.facts.append(fact);
}

fn termHash(term: Term) u64 {
    var hasher = std.hash.Wyhash.init(0);
    std.hash.autoHashStrat(&hasher, term, .Deep);
    return hasher.final();
}

fn match(self: *Derive, outer_bindings: []Binding, rule_name: Hash, fields: []Hash, body_clauses: []Hash) !void {
    const binding_count = fields.len;
    const bindings = outer_bindings[0..binding_count];

    var all_bindings_used = true;
    for (bindings) |binding| {
        if (!binding.matched) {
            all_bindings_used = false;
            break;
        }
    }

    if (all_bindings_used) {
        outer: for (bindings, fields) |binding, head_attribute| {
            const new_derivation = .{
                .rule = rule_name,
                .field = head_attribute,
                .value = binding.value,
            };
            const derivation_hash = termHash(new_derivation);
            for (self.unique_derivations.sliced_buffer()) |inner_derivation_hash| {
                if (derivation_hash == inner_derivation_hash) {
                    continue :outer;
                }
            }

            try self.unique_derivations.append(derivation_hash);
            
            try self.derivations.append(new_derivation);
        }
    }

    outer: for (0..self.groups_used) |group_index| {
        var new_match = false;

        const new_bindings = try self.bindings.create();
        for (bindings, 0..) |binding, inner_binding_index| {
            new_bindings.*[inner_binding_index] = binding;
        }

        for (self.facts.sliced_buffer()) |fact| {
            for (body_clauses) |body_clause| {
                if (fact.group == group_index and body_clause.hash_out == fact.body_clause.hash_out) {
                    for (bindings, fields, 0..) |binding, field, field_index| {
                        if ((binding.fixed or binding.matched) and fact.field.hash_out == field.hash_out and !std.meta.eql(binding.value, fact.value)) {
                            continue :outer;
                        }

                        if (!binding.matched and fact.field.hash_out == field.hash_out) {
                            new_match = true;
                            new_bindings.*[field_index] = .{
                                .matched = true,
                                .fixed = binding.fixed,
                                .value = fact.value,
                            };
                        }
                    }
                }
            }
        }

        if (new_match) {
            try self.match(new_bindings.*, rule_name, fields, body_clauses);
        }
    }
}

fn match1(self: *Derive, outer_bindings: []Binding, rule_name: Hash, fields: []Hash, body_clauses: []Hash) !void {
    const binding_count = fields.len;
    const bindings = outer_bindings[0..binding_count];

    var all_bindings_used = true;
    for (bindings) |binding| {
        if (!binding.matched) {
            all_bindings_used = false;
            break;
        }
    }

    if (all_bindings_used) {
        for (bindings, fields) |binding, head_attribute| {
            try self.derivations.append(.{
                .rule = rule_name,
                .field = head_attribute,
                .value = binding.value,
            });
        }
    }

    for (self.facts.sliced_buffer()) |fact| {
        outer: for (body_clauses) |body_clause| {
            var new_match = false;

            const new_bindings = try self.bindings.create();
            for (bindings, 0..) |binding, inner_binding_index| {
                new_bindings.*[inner_binding_index] = binding;
            }

            for (0..self.groups_used) |group_index| {
                if (fact.group == group_index and fact.body_clause.hash_out == body_clause.hash_out) {
                    // Check that the fact's field value matches all existing bindings
                    for (bindings, fields) |binding, field| {
                        // if (fact.field.hash_out == field.hash_out) {
                        //     switch (binding.value) {
                        //         .string => |str| {
                        //             std.debug.print("{s} - {s} - {}\n", .{ str, fact.value.string, std.meta.eql(binding.value, fact.value) });
                        //         },
                        //         else => {},
                        //     }
                        // }
                        if ((binding.fixed or binding.matched) and fact.field.hash_out == field.hash_out and !std.meta.eql(binding.value, fact.value)) {
                            break :outer;
                        }
                    }

                    for (bindings, fields, 0..) |binding, field, field_index| {
                        if (!binding.matched and fact.field.hash_out == field.hash_out) {
                            new_match = true;
                            new_bindings.*[field_index] = .{
                                .matched = true,
                                .fixed = binding.fixed,
                                .value = fact.value,
                            };
                        }
                    }
                }
            }

            if (new_match) {
                try self.match(new_bindings.*, rule_name, fields, body_clauses);
                return;
            }
        }
    }
}

pub fn deriveWithExistingBindings(self: *Derive, hashed_rule: Preprocessor.HashedRule, existing_bindings: []Binding) ![]align(1) Term {
    self.derivations.reset();
    self.bindings.reset();
    self.unique_derivations.reset();

    try self.match(existing_bindings, hashed_rule.head_name_hash, hashed_rule.head_attribute_hashes, hashed_rule.body_clause_hashes);

    return self.derivations.sliced_buffer();
}

pub fn derive(self: *Derive) ![]align(1) Term {
    self.derivations.reset();
    self.bindings.reset();
    self.unique_derivations.reset();

    for (self.preprocessor.hashed_rules.items) |hashed_rule| {
        const bindings = try self.bindings.create();
        for (0..hashed_rule.head_attribute_hashes.len) |binding_index| {
            bindings.*[binding_index] = .{
                .matched = false,
                .value = undefined,
            };
        }
        try self.match(self.bindings.buffer[0], hashed_rule.head_name_hash, hashed_rule.head_attribute_hashes, hashed_rule.body_clause_hashes);
    }

    return self.derivations.sliced_buffer();
}

pub fn init(allocator: std.mem.Allocator, preprocessor: *Preprocessor) !Derive {
    const facts = try FactsDoubleSlice.alloc(allocator);
    const derivations = try DerivationsDoubleSlice.alloc(allocator);
    const bindings = try BindingsDoubleSlice.alloc(allocator);
    const unique_derivations = try UniqueDerivationsDoubleSlice.alloc(allocator);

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
        .unique_derivations = unique_derivations,
        .bindings = bindings,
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

    var deriver = try init(alloc, preprocessor);
    _ = try deriver.derive();
}

test "Deriving Facts" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);

    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var deriver = try init(alloc, preprocessor);
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("session"), .value = .{ .session = 300 }, .group = 0 });
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("id"), .value = .{ .id = 3 }, .group = 0 });

    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("session"), .value = .{ .session = 100 }, .group = 1 });
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("id"), .value = .{ .id = 1 }, .group = 1 });

    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("session"), .value = .{ .session = 200 }, .group = 2 });
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("id"), .value = .{ .id = 2 }, .group = 2 });

    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 }, .group = 3 });
    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") }, .group = 3 });

    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 }, .group = 4 });
    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting info") }, .group = 4 });

    deriver.groups_used = 5;

    const actual_derived = try deriver.derive();
    // _ = actual_derived;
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

    var deriver = try init(alloc, preprocessor);
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("session"), .value = .{ .session = 200 }, .group = 0 });
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("id"), .value = .{ .id = 1 }, .group = 0 });
    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 }, .group = 1 });
    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") }, .group = 1 });
    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 }, .group = 2 });
    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting info") }, .group = 2 });

    deriver.groups_used = 3;

    const actual_derived = try deriver.derive();
    try testing.expectEqual(0, actual_derived.len);

    // _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;
}

test "Deriving with Fixed Fields" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);

    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var deriver = try init(alloc, preprocessor);
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("session"), .value = .{ .session = 100 }, .group = 0 });
    try deriver.addFact(.{ .body_clause = hash("PostId"), .field = hash("id"), .value = .{ .id = 2 }, .group = 0 });
    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 }, .group = 1 });
    try deriver.addFact(.{ .body_clause = hash("PostName"), .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") }, .group = 1 });
    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 }, .group = 2 });
    try deriver.addFact(.{ .body_clause = hash("PostBody"), .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting info") }, .group = 2 });

    const binding_count = 4;

    const bindings = try deriver.bindings.create();
    for (0..binding_count) |binding_index| {
        bindings.*[binding_index] = .{
            .matched = false,
            .fixed = false,
            .value = undefined,
        };
    }

    bindings.*[1] = .{
        .matched = false,
        .fixed = true,
        .value = .{ .id = 1 },
    };

    var hashed_rule: ?Preprocessor.HashedRule = null;
    for (deriver.preprocessor.hashed_rules.items) |inner_hashed_rule| {
        if (std.mem.eql(u8, inner_hashed_rule.head_name, "PostForm")) {
            hashed_rule = inner_hashed_rule;
            break;
        }
    }

    const actual_derived = try deriver.deriveWithExistingBindings(hashed_rule.?, bindings.*);

    try testing.expectEqual(0, actual_derived.len);

    // _ = pretty.print(alloc, actual_derived, .{}) catch unreachable;
}
