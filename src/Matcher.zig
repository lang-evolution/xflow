const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const Reporter = @import("./Reporter.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

const Matcher = @This();

reporter: *Reporter,
preprocessor: *Preprocessor,

pub fn runQueryTests(self: *Matcher, imported_items: []const Importer.ImportedItem) !bool {
    _ = self;
    _ = imported_items;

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
