const std = @import("std");
const Parser = @import("./Parser.zig");
const Output = Parser.Output;

allocator: std.mem.Allocator,
depth: usize = 0,

const Flattener = @This();

pub const TerminalWithNonTerminals = struct {
    []const u8,
    std.ArrayList([]const u8),
};

pub fn printFlattenedOutput(flattened_output: std.ArrayList(TerminalWithNonTerminals)) void {
    for (flattened_output.items) |item| {
        std.debug.print("\nitem {s:14}", .{ item[0] });
        for (item[1].items) |non_terminal| {
            std.debug.print(" -- {s:3}", .{non_terminal});
        }
    }
    std.debug.print("\n", .{});
}

fn addNonTerminal(terminals_with_non_terminals: std.ArrayList(TerminalWithNonTerminals), non_terminal: []const u8) !void {
    for (0..terminals_with_non_terminals.items.len) |item_index| {
        try terminals_with_non_terminals.items[item_index][1].append(non_terminal);
    }
}

fn flattenInner(self: *Flattener, output: Output) !std.ArrayList(TerminalWithNonTerminals) {
    var result = std.ArrayList(TerminalWithNonTerminals).init(self.allocator);
    if (output.token) |token| {
        if (token.lexeme) |lexeme| {
            const depths = std.ArrayList([]const u8).init(self.allocator);
            try result.append(.{ lexeme, depths });

            self.depth += 1;
        }
    }

    if (output.inner_left) |inner_left| {
        const inner_left_results = try self.flattenInner(inner_left.*);
        try addNonTerminal(inner_left_results, output.result);
        try result.appendSlice(inner_left_results.items);
    }

    if (output.inner_right) |inner_right| {
        const inner_right_results = try self.flattenInner(inner_right.*);
        try addNonTerminal(inner_right_results, output.result);
        try result.appendSlice(inner_right_results.items);
    }

    return result;
}

pub fn flattenOutput(allocator: std.mem.Allocator, output: Output) !std.ArrayList(TerminalWithNonTerminals) {
    var flattener = Flattener{ .allocator = allocator };
    return flattener.flattenInner(output);
}
