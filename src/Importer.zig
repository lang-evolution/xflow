const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");
const NamespaceFile = Preprocessor.NamespaceFile;

allocator: std.mem.Allocator,
imported_items: std.ArrayList(ImportedItem),
existing_imports: std.StringHashMap(void),

const Importer = @This();

const ImporterErrors = error{
    OutOfMemory,
};

pub const ImportedItem = struct {
    item: Syntax.Item,
    namespace_file: *NamespaceFile,
    import_abs_path: ?[]const u8 = null,
};

fn errorExit(path: []const u8) noreturn {
    std.debug.print("unable to open file at path: \"{s}\"\n", .{path});
    std.os.exit(1);
}

fn importSource(self: *Importer, src: []const u8, rel_path: []const u8, abs_path: []const u8) !void {
    const reporter = try Reporter.init(self.allocator);
    const namespace_file = try self.allocator.create(NamespaceFile);
    namespace_file.* = NamespaceFile{ .src = src, .rel_path = rel_path, .abs_path = abs_path };

    const scan = Scanner.scan(self.allocator, src, reporter, namespace_file) catch {
        std.os.exit(1);
    };

    const xflow_file = Parser.parseLeaky(self.allocator, Syntax.XFlowFile, scan.tokens.items, reporter, namespace_file) catch {
        std.os.exit(1);
    };

    for (xflow_file.items) |item| {
        switch (item) {
            .import => |inner_import| {
                const inner_path = inner_import.path.term_value.?;
                if (std.mem.eql(u8, inner_path, "std")) {
                    const std_source = @embedFile("./std.xfl");
                    try self.importSource(std_source, "std", "/std/should/never/import/a");
                } else {
                    const prev_dir = std.fs.path.dirname(abs_path) orelse "/";
                    const import_abs_path = try std.fs.path.resolve(self.allocator, &.{ prev_dir, inner_path });
                    try self.import(import_abs_path);
                    try self.imported_items.append(.{ .item = item, .namespace_file = namespace_file, .import_abs_path = import_abs_path });
                }
            },
            else => {
                try self.imported_items.append(.{ .item = item, .namespace_file = namespace_file });
            },
        }
    }
}

pub fn import(self: *Importer, path: []const u8) ImporterErrors!void {
    const abs_path = std.fs.cwd().realpathAlloc(self.allocator, path) catch {
        errorExit(path);
    };

    if (self.existing_imports.contains(abs_path)) {
        return;
    }

    try self.existing_imports.put(abs_path, {});

    var file = std.fs.cwd().openFile(abs_path, .{}) catch {
        errorExit(abs_path);
    };
    defer file.close();

    const src = file.readToEndAlloc(self.allocator, 9999999) catch {
        errorExit(abs_path);
    };

    const cwd_path = std.fs.cwd().realpathAlloc(self.allocator, ".") catch {
        errorExit(abs_path);
    };
    const relative_path = std.fs.path.relative(self.allocator, cwd_path, abs_path) catch {
        errorExit(abs_path);
    };

    try self.importSource(src, relative_path, abs_path);
}

pub fn init(allocator: std.mem.Allocator) Importer {
    return .{
        .allocator = allocator,
        .imported_items = std.ArrayList(ImportedItem).init(allocator),
        .existing_imports = std.StringHashMap(void).init(allocator),
    };
}
