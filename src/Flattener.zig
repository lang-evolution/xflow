const std = @import("std");
const Parser = @import("./Parser.zig");
const Output = Parser.Output;

allocator: std.mem.Allocator,
depth: usize = 0,

const Flattener = @This();

pub const TerminalWithDepth = struct { []const u8, usize };

pub fn printFlattenedOutput(flattened_output: std.ArrayList(TerminalWithDepth)) void {
    for (flattened_output.items) |item| {
        std.debug.print("\nitem {s} -- {}\n", .{ item[0], item[1] });
    }
}

fn flattenInner(self: *Flattener, output: Output) !std.ArrayList(TerminalWithDepth) {
    var result = std.ArrayList(TerminalWithDepth).init(self.allocator);
    if (output.token) |token| {
        if (token.lexeme) |lexeme| {
            try result.append(.{ lexeme, self.depth });
        }
    }

    if (output.inner_left) |inner_left| {
        const inner_left_results = try self.flattenInner(inner_left.*);
        try result.appendSlice(inner_left_results.items);
    }

    if (output.inner_right) |inner_right| {
        const inner_right_results = try self.flattenInner(inner_right.*);
        try result.appendSlice(inner_right_results.items);
    }
    
    self.depth += 1;

    return result;
}

pub fn flattenOutput(allocator: std.mem.Allocator, output: Output) !std.ArrayList(TerminalWithDepth) {
    var flattener = Flattener{ .allocator = allocator };
    return flattener.flattenInner(output);    
}
