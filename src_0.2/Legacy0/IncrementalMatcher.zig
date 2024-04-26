const std = @import("std");
const testing = std.testing;
const Preprocessor = @import("./Preprocessor.zig");
const ForLoop = Preprocessor.ForLoop;
const BuiltinValueType = Preprocessor.BuiltinValueType;
const BuiltinValue = Preprocessor.BuiltinValue;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const pretty = @import("pretty");

const IncrementalMatcher = @This();

const Diffs = DoubleSlice(ForLoopDiffs, 1024);
const DiffItems = DoubleSlice(DiffItem, 128);
const Facts = DoubleSlice(Fact, 1024);
const FactFields = DoubleSlice(BuiltinValue, 32);
const IndexedFacts = DoubleSlice(IndexedFact, 1024);
const Derivations = DoubleSlice(Derivation, 1024);
// const FactSources = DoubleSlice(u64, 1024);

for_loops: []const ForLoop,
diffs: Diffs,
new_facts: Facts,
indexed_facts: IndexedFacts,
new_indexed_facts: IndexedFacts,
fact_fields: FactFields,

pub const IndexedFact = struct {
    primary_keys_hash: u64 = 0,
    body_clause: u64 = 0,
    fields: FactFields,
};

pub const Fact = struct {
    body_clause: u64 = 0,
    fields: FactFields,
};

pub const ForLoopDiffs = struct {
    for_loop_hash: u64 = 0,
    diff_items: DiffItems,
};

pub const DiffItem = struct {
    primary_keys_hash: u64 = 0,
    operation: DiffOperation = .remove,
};

pub const AddPosition = union(enum) {
    first: void,
    after: u64,
};

pub const DiffAdd = struct {
    values: []const BuiltinValue,
    position: AddPosition,
};

pub const DiffUpate = struct {
    values: []const ?BuiltinValue,
    position: u64,
};

pub const DiffOperation = union(enum) {
    add: DiffAdd,
    update: DiffUpate,
    remove: void,
};

pub const Derivation = struct {
    rule: u64 = 0,
    fields: FactFields,
};

pub fn match(self: *IncrementalMatcher, derivations: *Derivations, session: u64) !void {
    self.new_indexed_facts.reset();

    _ = session;
    _ = derivations;

    // calculate new indexed facts

    for (self.for_loops) |for_loop| {
        for (for_loop.body_clauses) |body_clause| {
            for (self.new_facts.slicedBuffer()) |new_fact| {
                if (new_fact.body_clause == body_clause.hash) {
                    var hasher = std.hash.XxHash3.init(body_clause.hash);

                    for (body_clause.fields, new_fact.fields.slicedBuffer()) |field_index, field_value| {
                        const field = for_loop.fields[field_index];
                        if (field.primary) {
                            hasher.update(&std.mem.toBytes(field_value));
                        }
                    }

                    var indexed_fact: ?*IndexedFact = null;

                    const primary_keys_hash = hasher.final();
                    for (self.new_indexed_facts.slicedBuffer()) |*new_indexed_fact| {
                        if (new_indexed_fact.primary_keys_hash == primary_keys_hash) {
                            indexed_fact = new_indexed_fact;
                        }
                    }

                    const new_indexed_fact = indexed_fact orelse try self.new_indexed_facts.create();
                    new_indexed_fact.primary_keys_hash = primary_keys_hash;
                    new_indexed_fact.body_clause = body_clause.hash;
                    new_indexed_fact.fields.copyFromOther(new_fact.fields);
                }
            }
        }
    }

    // for (self.indexed_facts
}

pub fn init(allocator: std.mem.Allocator, for_loops: []const ForLoop) !IncrementalMatcher {
    const diffs = try Diffs.alloc(allocator);
    for (diffs.buffer) |*inner_diffs| {
        inner_diffs.* = .{
            .diff_items = try DiffItems.allocDef(allocator, .{}),
        };
    }

    const new_facts = try Facts.alloc(allocator);
    for (new_facts.buffer) |*new_fact| {
        new_fact.* = .{
            .fields = try FactFields.allocDef(allocator, .{ .session = 0 }),
        };
    }

    const indexed_facts = try IndexedFacts.alloc(allocator);
    for (indexed_facts.buffer) |*indexed_fact| {
        indexed_fact.* = .{
            .fields = try FactFields.allocDef(allocator, .{ .session = 0 }),
        };
    }

    const new_indexed_facts = try IndexedFacts.alloc(allocator);
    for (new_indexed_facts.buffer) |*indexed_fact| {
        indexed_fact.* = .{
            .fields = try FactFields.allocDef(allocator, .{ .session = 0 }),
        };
    }

    const fact_fields = try FactFields.alloc(allocator);

    return .{
        .for_loops = for_loops,
        .diffs = diffs,
        .new_facts = new_facts,
        .indexed_facts = indexed_facts,
        .new_indexed_facts = new_indexed_facts,
        .fact_fields = fact_fields,
    };
}

test {
    const allocator = std.heap.page_allocator;

    const for_loops: []const ForLoop = &.{
        .{
            .for_loop = 1000,
            .sort = &.{.{ .field = .{ .static_value = 3 }, .direction = .{ .static_value = .descending } }},
            .pagination = null,
            // PostForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .binding = .session },
                // Id
                .{ .primary = true, .ty = .id, .binding = .none },
                // Deleted
                .{ .primary = false, .ty = .boolean, .binding = .none },
                // Comment Page
                .{ .primary = false, .ty = .int, .binding = .none },
            },
            .field_usages = &.{
                .{ .field = 0 },
                .{ .field = 1 },
                .{ .field = 2 },
                .{ .field = 3 },
            },
            .body_clauses = &.{
                // Post Id
                .{ .hash = 10, .fields = &.{ 0, 1 } },
                // Post Name
                .{ .hash = 20, .fields = &.{ 0, 2 } },
                // Post Comment Page
                .{ .hash = 30, .fields = &.{ 0, 3 } },
            },
        },
        .{
            .for_loop = 2000,
            .sort = &.{},
            .pagination = .{ .page_index = .{ .for_loop_var = .{ .id = 1000, .field = 3 } }, .page_size = .{ .static_value = 10 } },
            // CommentForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .binding = .none },
                // Post Id
                .{ .primary = true, .ty = .id, .binding = .{ .for_loop_var = .{ .id = 1000, .field = 1 } } },
                // Id
                .{ .primary = true, .ty = .id, .binding = .none },
                // Body
                .{ .primary = false, .ty = .string, .binding = .none },
                // Deleted
                .{ .primary = false, .ty = .boolean, .binding = .{ .static_value = .{ .boolean = false } } },
            },
            .field_usages = &.{
                .{ .field = 0 },
                .{ .field = 1 },
                .{ .field = 2 },
                .{ .field = 3 },
                .{ .field = 4 },
            },
            .body_clauses = &.{
                // Comment Id
                .{ .hash = 40, .fields = &.{ 0, 1, 2 } },
                // Comment Body
                .{ .hash = 50, .fields = &.{ 0, 1, 3 } },
                // Comment Deleted
                .{ .hash = 60, .fields = &.{ 0, 1, 4 } },
            },
        },
        .{
            .for_loop = 3000,
            .sort = &.{},
            .pagination = null,
            // PostCommentCount
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .binding = .none },
                // Post Id
                .{ .primary = true, .ty = .id, .binding = .none },
                // Id
                .{ .primary = true, .ty = .id, .binding = .none },
            },
            .field_usages = &.{
                .{ .field = 0 },
                .{ .field = 1 },
                .{ .field = 2, .aggregation_function = .count },
            },
            .body_clauses = &.{
                // Comment Id
                .{ .hash = 40, .fields = &.{ 0, 1, 2 } },
            },
        },
    };

    var incremental_matcher = try init(allocator, for_loops);

    {
        var fact = try incremental_matcher.new_facts.create();
        fact.body_clause = 10;

        try fact.fields.append(.{ .session = 333 });
        try fact.fields.append(.{ .id = 0 });
    }

    {
        var fact = try incremental_matcher.new_facts.create();
        fact.body_clause = 20;

        try fact.fields.append(.{ .session = 333 });
        try fact.fields.append(.{ .string = copyIntoBuiltinString("post-name") });
    }

    {
        var fact = try incremental_matcher.new_facts.create();
        fact.body_clause = 30;

        try fact.fields.append(.{ .session = 333 });
        try fact.fields.append(.{ .string = copyIntoBuiltinString("post-body") });
    }

    {
        var fact = try incremental_matcher.new_facts.create();
        fact.body_clause = 30;

        try fact.fields.append(.{ .session = 333 });
        try fact.fields.append(.{ .string = copyIntoBuiltinString("33") });
    }

    try incremental_matcher.match(undefined, 333);
    // _ = pretty.print(allocator, incremental_matcher.new_indexed_facts.slicedBuffer(), .{ .arr_max_len = 5 }) catch unreachable;
}
