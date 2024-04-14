const std = @import("std");
const testing = std.testing;
const Preprocessor = @import("./Preprocessor.zig");
const Reporter = @import("./Reporter.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Namespace = Preprocessor.Namespace;
const QueryTest = @import("./Syntax/test.zig").QueryTest;
const max_fields = Preprocessor.max_fields;
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinString = Preprocessor.BuiltinString;

const max_reducers = 32;

const Matcher = @This();

const Fields = DoubleSlice(BuiltinValue, max_fields);
const ReducerBindings = DoubleSlice(BuiltinValue, max_reducers);

reporter: *Reporter,
preprocessor: *Preprocessor,
reducer_bindings: ReducerBindings,

pub const Sort = union {
    field_name: BuiltinString,
    field_index: usize,
};

pub const Page = struct {
    index: usize,
    size: usize,
};

fn match(comptime OutputSize: usize, self: *Matcher, inputs: []Fields, outputs: *DoubleSlice(OutputSize, Fields), rule_hash: u64, initial_field_values: [max_fields]?BuiltinValue, sort: Sort, page: Page) !void {

    // var rule: ?

    self.reducer_bindings.reset();

    _ = inputs;
    _ = outputs;
    _ = rule_hash;
    _ = initial_field_values;
    _ = sort;
    _ = page;

    return error.NotImplented;
}

pub fn runQueryTest(self: *Matcher, namespace: Namespace, query_test: QueryTest) !void {
    _ = self;
    _ = namespace;
    _ = query_test;
}

pub fn runQueryTests(self: *Matcher, imported_items: []const Importer.ImportedItem) !bool {
    for (imported_items) |imported_item| {
        switch (imported_item.item) {
            .test_variant => |test_variant| {
                switch (test_variant) {
                    .query_test => |query_test| {
                        try self.runQueryTest(imported_item.namespace, query_test);
                    },
                    else => {},
                }
            },
            else => {},
        }
    }

    return true;
}

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor) !*Matcher {
    const matcher = try allocator.create(Matcher);
    matcher.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .reducer_bindings = try ReducerBindings.alloc(allocator),
    };
    return matcher;
}

test "Fixed Body Field" {
   

    const rules = &.{
        .hash = 0,
        .body_clauses = &.{
            .{ },
        },
    };

    _ = rules;

    try testing.expect(false);
}
