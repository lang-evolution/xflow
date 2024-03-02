const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const Renderer = @import("./Renderer.zig");

const max_saves = 1024;

current_element: u32 = 0,
saves: []*const expr.SaveExpr,
saves_used: usize = 0,

const RenderContext = @This();

pub fn recieveSavePayload(render_context: *RenderContext, payload: []const u8) void {
    _ = render_context;
    const deserialized = std.mem.bytesToValue(Renderer.SavePayload, payload);
    const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);
    std.debug.print("got input {s}\n", .{input});
}

pub fn init(allocator: std.mem.Allocator) RenderContext {
    return .{
        .saves = allocator.alloc(*const expr.SaveExpr, max_saves) catch unreachable,
    };
}
