const std = @import("std");
const testing = std.testing;
const Preprocessor = @import("./Preprocessor.zig");
const ForLoop = Preprocessor.ForLoop;
const BuiltinValueType = Preprocessor.BuiltinValueType;
const BuiltinValue = Preprocessor.BuiltinValue;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

const IncrementalMatcher = @This();

const Diffs = DoubleSlice(ForLoopDiffs, 1024);
const DiffItems = DoubleSlice(DiffItem, 128);
const Facts = DoubleSlice(Fact, 1024);
const FactFields = DoubleSlice(BuiltinValue, 32);
const IndexedFacts = DoubleSlice(IndexedFact, 1024);

for_loops: []const ForLoop,
diffs: Diffs,
new_facts: Facts,
indexed_facts: IndexedFacts,
new_indexed_facts: IndexedFacts,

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
    for_loop: u64 = 0,
    diff_items: DiffItems,
};

pub const DiffItem = struct {
    hash: u64,
    operation: DiffOperation,
};

pub const DiffOperation = union(enum) {
    add: []const BuiltinValue,
    update: []const ?BuiltinValue,
    remove: void,
};

pub fn match(self: *IncrementalMatcher) !void {

    // calculate new indexed facts

    // 
    
    _ = self;
}

pub fn init(allocator: std.mem.Allocator, for_loops: []const ForLoop) !IncrementalMatcher {
    const diffs = try Diffs.alloc(allocator);
    for (diffs.buffer) |*inner_diffs| {
        inner_diffs.* = .{
            .diff_items = try DiffItems.alloc(allocator),
        };
    }

    const new_facts = try Facts.alloc(allocator);
    for (new_facts.buffer) |*new_fact| {
        new_fact.* = .{
            .fields = try FactFields.alloc(allocator),
        };
    }

    const indexed_facts = try IndexedFacts.alloc(allocator);
    for (indexed_facts.buffer) |*indexed_fact| {
        indexed_fact.* = .{
            .fields = try FactFields.alloc(allocator),
        };
    }

    const new_indexed_facts = try IndexedFacts.alloc(allocator);
    for (new_indexed_facts.buffer) |*indexed_fact| {
        indexed_fact.* = .{
            .fields = try FactFields.alloc(allocator),
        };
    }

    return .{
        .for_loops = for_loops,
        .diffs = diffs,
        .new_facts = new_facts,
        .indexed_facts = indexed_facts,
        .new_indexed_facts = new_indexed_facts,
    };
}

test {
    const allocator = std.heap.page_allocator;

    const for_loops: []const ForLoop = &.{
        .{
            .for_loop = 1000,
            // PostForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .binding = .none },
                // Id
                .{ .primary = true, .ty = .id, .binding = .none },
                // Name
                .{ .primary = false, .ty = .string, .binding = .none },
                // Body
                .{ .primary = false, .ty = .string, .binding = .none },
            },
            .body_clauses = &.{
                // Post Id
                .{ .name = 10, .fields = &.{ 0, 1 } },
                // Post Name
                .{ .name = 20, .fields = &.{ 0, 2 } },
                // Post Body
                .{ .name = 30, .fields = &.{ 0, 3 } },
            },
        },
        .{
            .for_loop = 2000,
            // CommentForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .binding = .none },
                // Post Id
                .{ .primary = true, .ty = .id, .binding = .{ .for_loop = .{ .id = 1000, .field = 1 } } },
                // Id
                .{ .primary = true, .ty = .id, .binding = .none },
                // Body
                .{ .primary = false, .ty = .string, .binding = .none },
                // Deleted
                .{ .primary = false, .ty = .string, .binding = .{ .static_value = .{ .string = copyIntoBuiltinString("false") } } },
            },
            .body_clauses = &.{
                // Comment Id
                .{ .name = 40, .fields = &.{ 0, 1, 2 } },
                // Comment Body
                .{ .name = 50, .fields = &.{ 0, 1, 3 } },
                // Comment Deleted
                .{ .name = 60, .fields = &.{ 0, 1, 4 } },
            },
        },
    };

    var incremental_matcher = try init(allocator, for_loops);
    try incremental_matcher.match();
}
