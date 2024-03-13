const std = @import("std");
const testing = std.testing;
const Preprocessor = @import("./Preprocessor.zig");
const ForLoop = Preprocessor.ForLoop;
const BuiltinValueType = Preprocessor.BuiltinValueType;
const BuiltinValue = Preprocessor.BuiltinValue;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;

const IncrementalMatcher = @This();

for_loops: []const ForLoop,

pub const Fact = struct {
    body_clause: []const u8,
    fields: []const BuiltinValue,
};

pub const ForLoopDiffs = struct {
    for_loop: u64,
    diffs: []const Diff,
};

pub const Diff = struct {
    hash: u64,
    operation: DiffOperation,
};

pub const DiffOperation = union(enum) {
    add: []const BuiltinValue,
    update: []const ?BuiltinValue,
    remove: void,
};

pub fn match(self: *IncrementalMatcher, prev_facts: []const Fact, new_facts: []const Fact) []const ForLoopDiffs {
    _ = self;
    _ = new_facts;
    _ = prev_facts;
    
    return &.{};
}

pub fn init(allocator: std.mem.Allocator, for_loops: []const ForLoop) !IncrementalMatcher {
    _ = allocator;
    return .{
        .for_loops = for_loops,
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
                .{ .primary = true, .ty = .session, .static_value = null, .ref = .{ .session = 333 } },
                // Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = null },
                // Name
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
                // Body
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
            },
            .body_clauses = &.{
                .{ .name = "PostId", .fields = &.{ 0, 1 } },
                .{ .name = "PostName", .fields = &.{ 0, 2 } },
                .{ .name = "PostBody", .fields = &.{ 0, 3 } },
            },
        },
        .{
            .for_loop = 2000,
            // CommentForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .static_value = null, .ref = null },
                // Post Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = .{ .for_loop = .{ .id =  1000, .field = 1 } } },
                // Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = null },
                // Body
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
                // Deleted
                .{ .primary = false, .ty = .string, .static_value = .{ .string = copyIntoBuiltinString("false") }, .ref = null },
            },
            .body_clauses = &.{
                .{ .name = "CommentId", .fields = &.{ 0, 1, 2 } },
                .{ .name = "CommentBody", .fields = &.{ 0, 1, 3 } },
                .{ .name = "CommentDeleted", .fields = &.{ 0, 1, 4 } },
            },
        },
    };

    const prev_facts: []const Fact = &.{
        .{
            .body_clause = "",
            .fields = &.{},
        },
    };

    const new_facts: []const Fact = &.{
        .{
            .body_clause = "",
            .fields = &.{},
        },
    };

    var incremental_matcher = try init(allocator, for_loops);
    _ = incremental_matcher.match(prev_facts, new_facts);
}
