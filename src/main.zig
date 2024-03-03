const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const reporter = @import("./reporter.zig");
const Server = @import("./Server.zig");

pub fn main() !void {

    std.log.info("Allocating everything statically...", .{});
    
    const stdin = std.io.getStdIn();

    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const src = try stdin.readToEndAlloc(alloc, 9999999);

    const scan = Scanner.init(alloc, src);
    const parse_result = try Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items);

    switch (parse_result) {
        .failure_options => {
            std.debug.print("{s}\n", .{try reporter.reportOutput(alloc, Syntax.XFlowFile, parse_result, src)});
        },
        .success_result => |xflow_file| {
            try Server.serve(alloc, xflow_file);
        },
    }
}
