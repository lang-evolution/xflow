const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const Server = @import("./Server.zig");
const Preprocessor = @import("./Preprocessor.zig");

pub fn main() !void {
    std.log.info("Allocating everything statically...", .{});

    const stdin = std.io.getStdIn();

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const src = try stdin.readToEndAlloc(alloc, 9999999);
    const reporter = try Reporter.init(alloc, src);

    const scan = Scanner.scan(alloc, src, reporter) catch {
        std.os.exit(1);
    };
    
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items, reporter) catch {
        std.os.exit(1);
    };

    _ = xflow_file;

    // const preprocessor = Preprocessor.init(alloc, xflow_file, reporter) catch {
    //     std.os.exit(1);
    // };
    // _ = preprocessor;
    
    // Server.serve(alloc) catch |err| {
    //     std.log.warn("Server error: {}", .{err});
    //     std.os.exit(1);
    // };
}
