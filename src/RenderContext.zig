const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const Renderer = @import("./Renderer.zig");
const Derive = @import("./Derive.zig");
const Eval = @import("./Eval.zig");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinString = Preprocessor.BuiltinString;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

const SavesDoubleSlice = DoubleSlice(Save, 1024);
const DeletesDoubleSlice = DoubleSlice(Delete, 1024);
const VariablesDoubleSlice = DoubleSlice(Variable, 1024);
const QueryRenderContextDoubleSlice = DoubleSlice(usize, 1024);
const FactsToAddDoubleSlice = DoubleSlice(Derive.FieldAndValue, 128);

derive: *Derive,
preprocessor: *Preprocessor,
saves: SavesDoubleSlice,
deletes: DeletesDoubleSlice,
variables: VariablesDoubleSlice,
query_render_contexts: QueryRenderContextDoubleSlice,
facts_to_add: FactsToAddDoubleSlice,
current_element: u32 = 0,
variable_contexts_used: usize = 0,

pub const Save = struct {
    var_context: usize = 0,
    expr: expr.SaveExpr = undefined,
};

pub const Delete = struct {
    var_context: usize = 0,
    expr: expr.DeleteExpr = undefined,
};

pub const Variable = struct {
    context: usize = 0,
    name: []const u8,
    property: ?[]const u8 = null,
    value: BuiltinValue,
};

const RenderContext = @This();

pub fn addVariablesToContext(self: *RenderContext, variables: []const Variable, old_context: usize) !usize {
    const new_context = self.variable_contexts_used;
    self.variable_contexts_used += 1;

    // Copy variables from old context to new context
    for (self.variables.sliced_buffer()) |variable| {
        if (variable.context == old_context) {
            try self.variables.append(.{
                .context = new_context,
                .name = variable.name,
                .value = variable.value,
            });
        }
    }

    // Add additional new variables
    for (variables) |variable| {
        try self.variables.append(.{
            .context = new_context,
            .name = variable.name,
            .value = variable.value,
        });
    }

    return new_context;
}

pub fn recieveActionPayload(self: *RenderContext, payload: []const u8) void {
    const deserialized = std.mem.bytesToValue(Renderer.ActionPayload, payload);

    switch (deserialized.action) {
        .save => {
            const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);

            if (deserialized.action_index >= self.saves.used) {
                std.log.warn("Save index out of range: actual = {}, max = {}\n", .{ deserialized.action_index, self.saves.used });
            } else {
                const save = self.saves.buffer[deserialized.action_index];
                Eval.addFactsFromSaves(self, save.var_context, input, save.expr) catch |eval_error| {
                    std.log.warn("Eval error: {}\n", .{eval_error});
                };
            }
        },
        .delete => {
            std.debug.print("handle delete TODO\n",.{});
        },
    }
}

pub fn onUsed(self: *RenderContext) !void {
    _ = try self.addVariablesToContext(&.{.{ .name = "session", .value = .{ .session = std.crypto.random.int(u64) } }}, 0);
}

pub fn init(allocator: std.mem.Allocator, derive: *Derive, preprocessor: *Preprocessor) !RenderContext {
    return .{
        .derive = derive,
        .saves = try SavesDoubleSlice.alloc(allocator),
        .deletes = try DeletesDoubleSlice.alloc(allocator),
        .variables = try VariablesDoubleSlice.alloc(allocator),
        .query_render_contexts = try QueryRenderContextDoubleSlice.alloc(allocator),
        .facts_to_add = try FactsToAddDoubleSlice.alloc(allocator),
        .preprocessor = preprocessor,
    };
}
