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
const Migrator = @import("./Migrator.zig");

const max_reducers = 32;

const QueryEngine = @This();

const Fields = DoubleSlice(BuiltinValue, max_fields);
const ReducerBindings = DoubleSlice(BuiltinValue, max_reducers);
const SortFields = DoubleSlice(Sort, max_fields);

reporter: *Reporter,
preprocessor: *Preprocessor,
reducer_bindings: ReducerBindings,
sort_fields: SortFields,
page: Page,

pub const Sort = union {
    field_name: BuiltinString,
    field_index: usize,
};

pub const Page = struct {
    page: usize,
    size: usize,
};

// fn match(comptime OutputSize: usize, self: *Matcher, inputs: []Fields, outputs: *DoubleSlice(OutputSize, Fields), rule_hash: u64, initial_field_values: [max_fields]?BuiltinValue, sort: Sort, page: Page) !void {
fn match(self: *QueryEngine, sort: Sort, page: Page) !void {
    // var rule: ?

    self.reducer_bindings.reset();

    // _ = inputs;
    // _ = outputs;
    // _ = rule_hash;
    // _ = initial_field_values;
    _ = sort;
    _ = page;

    return error.NotImplented;
}

pub fn runQueryTest(self: *QueryEngine, namespace: Namespace, query_test: QueryTest) !void {
    std.debug.print("running query test: {s}\n", .{query_test.name.term_value.?});

    // const sort = outer: {
    //     switch(query_test.test_sort) {

    //     }
    // };
    // _ = sort;

    // self.match(.{  })

    _ = self;
    _ = namespace;
}

pub fn runQueryTests(self: *QueryEngine, imported_items: []const Importer.ImportedItem) !bool {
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

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor) !*QueryEngine {
    const matcher = try allocator.create(QueryEngine);
    matcher.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .reducer_bindings = try ReducerBindings.alloc(allocator),
        .sort_fields = try SortFields.alloc(allocator),
        .page = .{
            .page = 0,
            .size = std.math.maxInt(usize),
        },
    };
    return matcher;
}

test "Fixed Body Field" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // to rerun the test when the source changes
    _ = @embedFile("parser_examples/query_engine.xfl");

    const main_import_path = "src/parser_examples/query_engine.xfl";
    var importer = Importer.init(alloc);

    _ = try importer.import(main_import_path);
    
    const reporter = try Reporter.init(alloc);
    const migrator = try Migrator.init(alloc);
    const preprocessor = try Preprocessor.init(alloc, importer.imported_items, reporter, migrator);
    
    const query_engine = try QueryEngine.init(alloc, reporter, preprocessor);
    const tests_succeeded = try query_engine.runQueryTests(importer.imported_items.items);

    try testing.expect(tests_succeeded);
}
