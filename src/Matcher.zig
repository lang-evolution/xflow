const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const Reporter = @import("./Reporter.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Namespace = Preprocessor.Namespace;
const QueryTest = @import("./Syntax/test.zig").QueryTest;

const Matcher = @This();

reporter: *Reporter,
preprocessor: *Preprocessor,

// fn match(self: *Matcher, 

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
    };
    return matcher;
}
