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
    field: u8,
    value: BuiltinValue,
};

pub fn match(self: *IncrementalMatcher, new_facts: []const Fact) void {
    _ = self;
    _ = new_facts;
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
                .{ .primary = true, .ty = .session, .static_value = null, .ref = null },
                // Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = null },
                // Name
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
                // Body
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
            },
        },
        .{
            .for_loop = 2000,
            // CommentForm
            .fields = &.{
                // Session
                .{ .primary = true, .ty = .session, .static_value = null, .ref = null },
                // Post Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = .{ .for_loop = 1000, .field = 1 } },
                // Id
                .{ .primary = true, .ty = .id, .static_value = null, .ref = null },
                // Body
                .{ .primary = false, .ty = .string, .static_value = null, .ref = null },
                // Deleted
                .{ .primary = false, .ty = .string, .static_value = .{ .string = copyIntoBuiltinString("false") }, .ref = null },
            },
        },
    };

    const new_facts: []const Fact = &.{};

    var incremental_matcher = try init(allocator, for_loops);
    incremental_matcher.match(new_facts);
}
