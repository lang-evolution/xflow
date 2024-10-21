const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const Server = @import("./Server.zig");
const Importer = @import("./Importer.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Migrator = @import("./Migrator.zig");
const Evaluator = @import("./Evaluator.zig");
const QueryEngine = @import("./QueryEngine.zig");
const Renderer = @import("./Renderer.zig");

pub fn main() !void {
    std.log.info("Allocating everything statically...", .{});

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const args = try std.process.argsAlloc(alloc);
    if (args.len < 2) {
        std.debug.print("Please supply a path to an xflow (.xfl) file as the first argument\n", .{});
        return;
    }
    const main_import_path = args[1];
    var importer = Importer.init(alloc);

    _ = try importer.import(main_import_path);
    
    std.log.info("Parser succeeded!", .{});

    const reporter = try Reporter.init(alloc);
    const migrator = try Migrator.init(alloc);
    const preprocessor = Preprocessor.init(alloc, importer.imported_items, reporter, migrator) catch {
        return;
    };
    
    std.log.info("Preprocessor succeeded!", .{});

    const evaluator = try Evaluator.init(alloc, reporter, preprocessor);
    if (try evaluator.runFunctionTests(importer.imported_items.items)) {
        std.log.info("All function tests succeeded!", .{});
    } else {
        return;
    }

    var query_engine = try QueryEngine.init(alloc, reporter, preprocessor, evaluator);
    if (try query_engine.runQueryTests(alloc, importer.imported_items.items)) {
        std.log.info("All query tests succeeded!", .{});
    } else {
        return;
    }

    const renderer = try Renderer.init(alloc, reporter, preprocessor, evaluator, importer.imported_items.items);

    Server.serve(alloc, renderer, query_engine) catch |err| {
        std.log.warn("Server error: {}", .{err});
        std.posix.exit(1);
    };
}
