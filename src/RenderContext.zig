const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const Renderer = @import("./Renderer.zig");
const Derive = @import("./Derive.zig");
const Eval = @import("./Eval.zig");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinString = Preprocessor.BuiltinString;

const max_saves = 1024;
const max_variables = 1024;

derive: *Derive,
preprocessor: *Preprocessor,
current_element: u32 = 0,
saves: []Save,
saves_used: usize = 0,
variables: []Variable,
variables_used: usize = 0,
variable_contexts_used: usize = 0,

pub const Save = struct {
    var_context: usize,
    expr: expr.SaveExpr,
};

pub const Variable = struct {
    context: usize = 0,
    name: []const u8,
    property: ?[]const u8 = null,
    value: BuiltinValue,
};

const RenderContext = @This();

pub fn addVariablesToContext(self: *RenderContext, variables: []const Variable, old_context: usize) usize {
    const new_context = self.variable_contexts_used;
    self.variable_contexts_used += 1;

    // Copy variables from old context to new context
    const initial_variables_used = self.variables_used;
    for (self.variables[0..initial_variables_used]) |variable| {
        if (variable.context == old_context) {
            self.variables[self.variables_used] = .{
                .context = new_context,
                .name = variable.name,
                .value = variable.value,
            };
            self.variables_used += 1;
        }
    }

    // Add additional new variables
    for (variables) |variable| {
        self.variables[self.variables_used] = .{
            .context = new_context,
            .name = variable.name,
            .value = variable.value,
        };
        self.variables_used += 1;
    }

    return new_context;
}

pub fn recieveSavePayload(self: *RenderContext, payload: []const u8) void {
    const deserialized = std.mem.bytesToValue(Renderer.SavePayload, payload);
    const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);

    if (deserialized.render_context_save_index >= self.saves_used) {
        std.log.warn("Save index out of range: actual = {}, max = {}\n", .{deserialized.render_context_save_index, self.saves_used});
    } else {
        const save = self.saves[deserialized.render_context_save_index];
        Eval.addFactsFromSaves(self, save.var_context, input, save.expr) catch |eval_error| {
            std.log.warn("Eval error: {}\n", .{eval_error});
        };
    }
}

pub fn onUsed(self: *RenderContext) void {
    _ = self.addVariablesToContext(&.{.{ .name = "session", .value = .{ .session = std.crypto.random.int(u64) } }}, 0);
}

pub fn init(allocator: std.mem.Allocator, derive: *Derive, preprocessor: *Preprocessor) !RenderContext {
    return .{
        .derive = derive,
        .saves = try allocator.alloc(Save, max_saves),
        .variables = try allocator.alloc(Variable, max_variables),
        .preprocessor = preprocessor,
    };
}
