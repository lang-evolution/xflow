const std = @import("std");
const expr = @import("./Syntax/expr.zig");

const max_saves = 1024;

current_element: u32 = 0,
saves: []*const expr.SaveExpr,
saves_used: usize = 0,

const RenderContext = @This();

pub fn init(allocator: std.mem.Allocator) RenderContext {
    return .{
        .saves = allocator.alloc(*const expr.SaveExpr, max_saves) catch unreachable,
    };
}
