const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");

allocator: std.mem.Allocator,
xflow_files: std.ArrayList(Syntax.XFlowFile),
existing_imports: std.StringHashMap(void),

const Importer = @This();

const ImporterErrors = error{
    OutOfMemory,
};

fn errorExit(path: []const u8) noreturn {
    std.debug.print("unable to open file at path: \"{s}\"\n", .{path});
    std.os.exit(1);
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
    const reporter = try Reporter.init(self.allocator, src, relative_path);

    const scan = Scanner.scan(self.allocator, src, reporter) catch {
        std.os.exit(1);
    };

    const xflow_file = Parser.parseLeaky(self.allocator, Syntax.XFlowFile, scan.tokens.items, reporter) catch {
        std.os.exit(1);
    };

    try self.xflow_files.append(xflow_file);

    const preprocessor = Preprocessor.init(self.allocator, xflow_file, reporter, self, abs_path) catch {
        std.os.exit(1);
    };
    _ = preprocessor;
}

pub fn init(allocator: std.mem.Allocator) Importer {
    return .{
        .allocator = allocator,
        .xflow_files = std.ArrayList(Syntax.XFlowFile).init(allocator),
        .existing_imports = std.StringHashMap(void).init(allocator),
    };
}
