const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const Renderer = @import("./Renderer.zig");
const Derive = @import("./Derive.zig");
const Eval = @import("./Eval.zig");

const max_saves = 1024;
const max_variables = 1024;

derive: *const Derive,
current_element: u32 = 0,
saves: []*const expr.SaveExpr,
saves_used: usize = 0,
variables: []Variable,
variables_used: usize = 0,

const Variable = struct {
    parent_id: u32,
    name: []const u8,
    value: Derive.Value,
};

const RenderContext = @This();

pub fn recieveSavePayload(self: *RenderContext, payload: []const u8) void {
    const deserialized = std.mem.bytesToValue(Renderer.SavePayload, payload);
    const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);
    const save_expr = self.saves[deserialized.render_context_save_index];

    Eval.addFactsFromSaves(self, input, save_expr.*);
}

pub fn onUsed(self: *RenderContext) void {
    self.variables[self.variables_used] = .{
        .parent_id = 0,
        .name = "session",
        .value = .{ .session = std.crypto.random.int(u64) },
    };
    self.variables_used += 1;
}

pub fn init(allocator: std.mem.Allocator, derive: *const Derive) RenderContext {
    return .{
        .derive = derive,
        .saves = allocator.alloc(*const expr.SaveExpr, max_saves) catch unreachable,
        .variables = allocator.alloc(Variable, max_variables) catch unreachable,
    };
}
