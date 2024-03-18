const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");

allocator: std.mem.Allocator,
xflow_files: std.ArrayList(Syntax.XFlowFile),

const Importer = @This();

pub fn import(self: *Importer, path: []const u8) !void {
    var file = std.fs.cwd().openFile(path, .{}) catch {
        std.debug.print("unable to open file at path: \"{s}\"", .{path});
        std.os.exit(1);
    };
    defer file.close();

    const src = try file.readToEndAlloc(self.allocator, 9999999);
    
    const reporter = try Reporter.init(self.allocator, src);

    const scan = Scanner.scan(self.allocator, src, reporter) catch {
        std.os.exit(1);
    };
    
    const xflow_file = Parser.parseLeaky(self.allocator, Syntax.XFlowFile, scan.tokens.items, reporter) catch {
        std.os.exit(1);
    };

    try self.xflow_files.append(xflow_file);
}

pub fn init(allocator: std.mem.Allocator) Importer {
    return .{
        .allocator = allocator,
        .xflow_files = std.ArrayList(Syntax.XFlowFile).init(allocator),
    };
}
