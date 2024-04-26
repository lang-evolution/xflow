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
const Facts = DoubleSlice(Fact, 1000 * 16);
const Derivations = DoubleSlice(Derivation, 1024 * 64);
const Bindings = DoubleSlice([]Binding, 1024);
pub const UniqueDerivations = DoubleSlice(u64, Facts.max_used);
const GroupHashes = DoubleSlice(GroupHash, Facts.max_used);
const DerivationDiffs = DoubleSlice(DerivationDiff, 1024);

facts: Facts,
derivations: Derivations,
bindings: Bindings,
unique_derivations: UniqueDerivations,
group_hashes: GroupHashes,
derivation_diffs: DerivationDiffs,
preprocessor: *Preprocessor,
fact_groups_used: u32 = 0,
derivation_groups_used: u32 = 0,

pub const Binding = struct {
    matched: bool = false,
    fixed: bool = false,
    value: BuiltinValue = undefined,
};

pub const GroupHash = struct {
    group_index: u32 = 0,
    hash: u32 = 0,
};

pub const Derivation = struct {
    rule_hash: Hash,
    rule: []const u8,
    field_hash: Hash,
    field: []const u8,
    value: BuiltinValue,
    group: u32,
    hash: u64,
};

pub const Fact = struct {
    body_clause: Hash,
    field: Hash,
    value: BuiltinValue,
    deleted: bool = false,
    group: u32,
};

pub const FieldAndValue = struct {
    field: Hash,
    value: BuiltinValue,
};

pub const DerivationHashes = struct {
    rule_hash: Hash,
    field_hash: Hash,
    value: BuiltinValue,
};

pub const DerivationDiff = union(enum) {
    add: Derivation,
    remove: u64,
};

pub fn calcDiffs(self: *Derive, derivations: []align(1) Derivation, prev_unique_derivations: []align(1) u64) ![]align(1) DerivationDiff {
    self.derivation_diffs.reset();
    for (self.unique_derivations.slicedBuffer()) |unique_derivation| {
        var added = true;
        for (prev_unique_derivations) |prev_unique_derivation| {
            if (unique_derivation == prev_unique_derivation) {
                added = false;
            }
        }

        if (added) {
            for (derivations) |derivation| {
                if (derivation.hash == unique_derivation) {
                    try self.derivation_diffs.append(.{
                        .add = derivation,
                    });
                }
            }
        }
    }

    for (prev_unique_derivations) |prev_unique_derivation| {
        var removed = true;
        for (self.unique_derivations.slicedBuffer()) |unique_derivation| {
            if (prev_unique_derivation == unique_derivation) {
                removed = false;
            }
        }
        if (removed) {
            try self.derivation_diffs.append(.{
                .remove = prev_unique_derivation,
            });
        }
    }

    return self.derivation_diffs.slicedBuffer();
}

pub fn addFacts(self: *Derive, body_clause_hash: Hash, field_and_values: []const FieldAndValue) !void {
    const group_index = self.fact_groups_used;
    self.fact_groups_used += 1;
    var hasher = std.hash.Wyhash.init(0);
    var primary_keys_exist = false;

    for (field_and_values) |field_and_value| {
        for (self.preprocessor.body_clauses.items) |body_clause| {
            if (body_clause.name.hash_out == body_clause_hash.hash_out) {
                std.hash.autoHashStrat(&hasher, body_clause_hash.hash_out, .Deep);

                for (body_clause.fields.items) |item| {
                    if (item.field.hash_out == field_and_value.field.hash_out) {
                        if (item.primary_key) {
                            std.hash.autoHashStrat(&hasher, field_and_value.field.hash_out, .Deep);
                            std.hash.autoHashStrat(&hasher, field_and_value.value, .Deep);
                            primary_keys_exist = true;
                        }
                    }
                }
            }
        }
    }

    var replace_group: ?u32 = null;

    if (primary_keys_exist) {
        const primary_keys_hash: u32 = @truncate(hasher.final());

        for (self.group_hashes.slicedBuffer()) |*group_hash| {
            if (group_hash.hash == primary_keys_hash) {
                replace_group = group_hash.group_index;
                group_hash.group_index = group_index;
                break;
            }
        }

        if (replace_group) |_| {} else {
            try self.group_hashes.append(.{
                .group_index = group_index,
                .hash = primary_keys_hash,
            });
        }
    }

    if (replace_group) |inner_replace_group| {
        for (self.facts.slicedBuffer()) |*fact| {
            if (fact.group == inner_replace_group) {
                for (field_and_values) |field_and_value| {
                    if (fact.field.hash_out == field_and_value.field.hash_out) {
                        fact.value = field_and_value.value;
                        fact.group = group_index;
                    }
                }
            }
        }
    } else {
        for (field_and_values) |field_and_value| {
            try self.facts.append(.{
                .body_clause = body_clause_hash,
                .field = field_and_value.field,
                .value = field_and_value.value,
                .group = group_index,
            });
        }
    }
}

fn derivationHash(derivation: DerivationHashes) u64 {
    var hasher = std.hash.Wyhash.init(0);
    std.hash.autoHashStrat(&hasher, derivation, .Deep);
    return hasher.final();
}

fn match(self: *Derive, outer_bindings: []Binding, hashed_rule: Preprocessor.HashedRule) !void {
    const binding_count = hashed_rule.head_attribute_hashes.len;
    const bindings = outer_bindings[0..binding_count];

    var all_bindings_used = true;
    for (bindings) |binding| {
        if (!binding.matched) {
            all_bindings_used = false;
            break;
        }
    }

    if (all_bindings_used) {
        self.derivation_groups_used += 1;
        outer: for (bindings, hashed_rule.head_attribute_hashes, hashed_rule.head_attributes) |binding, head_attribute_hash, head_attribute| {
            const derivation_hash = derivationHash(.{
                .rule_hash = hashed_rule.head_name_hash,
                .field_hash = head_attribute_hash,
                .value = binding.value,
            });

            for (self.unique_derivations.slicedBuffer()) |inner_derivation_hash| {
                if (derivation_hash == inner_derivation_hash) {
                    continue :outer;
                }
            }

            try self.unique_derivations.append(derivation_hash);

            try self.derivations.append(.{
                .rule_hash = hashed_rule.head_name_hash,
                .rule = hashed_rule.head_name,
                .field_hash = head_attribute_hash,
                .field = head_attribute,
                .value = binding.value,
                .group = self.derivation_groups_used,
                .hash = derivation_hash,
            });
        }
    }

    outer: for (0..self.fact_groups_used) |group_index| {
        var new_match = false;

        const new_bindings = try self.bindings.create();
        for (bindings, 0..) |binding, inner_binding_index| {
            new_bindings.*[inner_binding_index] = binding;
        }

        for (self.facts.slicedBuffer()) |fact| {
            if (!fact.deleted) {
                for (hashed_rule.body_clause_hashes) |body_clause| {
                    if (fact.group == group_index and body_clause.hash_out == fact.body_clause.hash_out) {
                        for (bindings, hashed_rule.head_attribute_hashes, 0..) |binding, field, field_index| {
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
        }

        if (new_match) {
            try self.match(new_bindings.*, hashed_rule);
        }
    }
}

pub fn deriveWithExistingBindings(self: *Derive, hashed_rule: Preprocessor.HashedRule, existing_bindings: []Binding) ![]align(1) Derivation {
    self.derivations.reset();
    self.unique_derivations.reset();

    try self.match(existing_bindings, hashed_rule);

    return self.derivations.slicedBuffer();
}

pub fn derive(self: *Derive) ![]align(1) Derivation {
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
        try self.match(self.bindings.buffer[0], hashed_rule);
    }

    return self.derivations.slicedBuffer();
}

pub fn init(allocator: std.mem.Allocator, preprocessor: *Preprocessor) !Derive {
    const facts = try Facts.alloc(allocator);
    const derivations = try Derivations.alloc(allocator);
    const bindings = try Bindings.alloc(allocator);
    const unique_derivations = try UniqueDerivations.alloc(allocator);
    const group_hashes = try GroupHashes.alloc(allocator);
    const derivation_diffs = try DerivationDiffs.alloc(allocator);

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
        .group_hashes = group_hashes,
        .derivation_diffs = derivation_diffs,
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

test "Primary Keys" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const reporter = try Reporter.init(alloc, rule_src);
    const scan = try Scanner.scan(alloc, rule_src, reporter);
    const xflow_file = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter);

    const preprocessor = try Preprocessor.init(alloc, xflow_file, reporter);

    var deriver = try init(alloc, preprocessor);

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("id"), .value = .{ .id = 1 } },
    });

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("id"), .value = .{ .id = 2 } },
    });

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("id"), .value = .{ .id = 3 } },
    });

    // _ = pretty.print(alloc, deriver.facts.sliced_buffer(), .{}) catch unreachable;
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

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 300 } },
        .{ .field = hash("id"), .value = .{ .id = 3 } },
    });

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("id"), .value = .{ .id = 1 } },
    });

    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 200 } },
        .{ .field = hash("id"), .value = .{ .id = 2 } },
    });

    try deriver.addFacts(hash("PostName"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") } },
    });

    try deriver.addFacts(hash("PostBody"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting information") } },
    });

    const actual_derived = try deriver.derive();
    // _ = actual_derived;

    // _ = pretty.print(alloc, deriver.facts.sliced_buffer(), .{}) catch unreachable;

    try testing.expectEqual(4, actual_derived.len);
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
    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 200 } },
        .{ .field = hash("id"), .value = .{ .id = 2 } },
    });

    try deriver.addFacts(hash("PostName"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") } },
    });

    try deriver.addFacts(hash("PostBody"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting information") } },
    });

    deriver.fact_groups_used = 3;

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
    try deriver.addFacts(hash("PostId"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("id"), .value = .{ .id = 2 } },
    });

    try deriver.addFacts(hash("PostName"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") } },
    });

    try deriver.addFacts(hash("PostBody"), &.{
        .{ .field = hash("session"), .value = .{ .session = 100 } },
        .{ .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting information") } },
    });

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
