const std = @import("std");
const Parser = @import("./Parser.zig");
const Scanner = @import("./Scanner.zig");
const Syntax = @import("./Syntax.zig");
const reporter = @import("./reporter.zig");

pub fn main() !void {
    const stdin = std.io.getStdIn();
    
    var arena = std.heap.ArenaAllocator.init(std.heap.page_allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const src = try stdin.readToEndAlloc(alloc, 9999999);
    
    const scan = Scanner.init(alloc, src);
    const actual = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items);
  
    std.debug.print("{s}\n", .{try reporter.reportOutput(alloc, Syntax.XFlowFile, actual, src)});
}
