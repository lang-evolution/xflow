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

const Saves = DoubleSlice(Save, 1024);
const Deletes = DoubleSlice(Delete, 1024);
const Variables = DoubleSlice(Variable, 1024);
const QueryRenderContexts = DoubleSlice(usize, 1024);
const FactsToAdd = DoubleSlice(Derive.FieldAndValue, 128);
const ItemBindings = DoubleSlice(Derive.Binding, 1024);
const IdInstanceBindings = DoubleSlice(IdInstanceBinding, 1024);

derive: *Derive,
preprocessor: *Preprocessor,
saves: Saves,
deletes: Deletes,
variables: Variables,
item_bindings: ItemBindings,
query_render_contexts: QueryRenderContexts,
facts_to_add: FactsToAdd,
id_instance_bindings: IdInstanceBindings,
current_element: u32 = 0,
variable_contexts_used: usize = 0,
id_instance_seed: u32 = 0,
id_instance_binding_contexts_used: usize = 0,

pub const IdInstanceState = struct {
    hash_state: u32 = 0,
    context: usize = 0,

    pub fn randomizeState(self: IdInstanceState) IdInstanceState {
        return .{
            .hash_state = std.crypto.random.int(u32),
            .context = self.context,
        };
    }

    pub fn newContext(self: IdInstanceState, hash_state: anytype, render_context: *RenderContext) !IdInstanceState {
        const new_context = render_context.id_instance_binding_contexts_used;
        render_context.id_instance_binding_contexts_used += 1;

        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, hash_state, .Deep);

        for (render_context.id_instance_bindings.sliced_buffer()) |id_instance_binding| {
            if (id_instance_binding.context == self.context) {
                try render_context.id_instance_bindings.append(.{
                    .context = new_context,
                    .name = id_instance_binding.name,
                    .state = id_instance_binding.state,
                });
            }
        }

        return .{
            .hash_state = @truncate(hasher.final()),
            .context = new_context,
        };
    }

    pub fn preexistingBindingState(self: IdInstanceState, name: []const u8, render_context: *RenderContext) ?u32 {
        for (render_context.id_instance_bindings.sliced_buffer()) |id_instance_binding| {
            if (id_instance_binding.context == self.context and std.mem.eql(u8, name, id_instance_binding.name)) {
                return id_instance_binding.state;
            }
        }

        return null;
    }

    pub fn addBinding(self: IdInstanceState, name: []const u8, render_context: *RenderContext) !u32 {
        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, name, .Deep);

        const state: u32 = @truncate(hasher.final());

        try render_context.id_instance_bindings.append(.{
            .context = self.context,
            .name = name,
            .state = state,
        });

        return state;
    }
};

pub const IdInstanceBinding = struct {
    context: usize = 0,
    name: []const u8 = "",
    state: u32 = 0,
};

pub const Save = struct {
    var_context: usize = 0,
    id_instance_state: IdInstanceState,
    expr: expr.SaveExpr = undefined,
};

pub const Delete = struct {
    var_context: usize = 0,
    id_instance_state: IdInstanceState,
    expr: expr.DeleteExpr = undefined,
};

pub const ItemOrBuiltinValue = union(enum) {
    item: ItemValue,
    builtin: BuiltinValue,
};

pub const ItemValue = struct {
    rule_name: []const u8,
    rule_bindings: []Derive.Binding,
};

pub const Variable = struct {
    context: usize = 0,
    name: []const u8,
    property: ?[]const u8 = null,
    kind: ItemOrBuiltinValue,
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
                .property = variable.property,
                .kind = variable.kind,
            });
        }
    }

    // Add additional new variables
    for (variables) |variable| {
        try self.variables.append(.{
            .context = new_context,
            .name = variable.name,
            .property = variable.property,
            .kind = variable.kind,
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
                Eval.addFactsFromSaves(self, save.var_context, input, save.expr, save.id_instance_state) catch |eval_error| {
                    std.log.warn("Eval error: {}\n", .{eval_error});
                };
            }
        },
        .delete => {
            const delete = self.deletes.buffer[deserialized.action_index];
            Eval.removeFactsFromDelete(self, delete.var_context, delete.expr, delete.id_instance_state) catch |eval_error| {
                std.log.warn("Eval error: {}\n", .{eval_error});
            };
        },
    }
}

pub fn onUsed(self: *RenderContext) !void {
    self.saves.reset();
    self.deletes.reset();
    self.variables.reset();
    self.query_render_contexts.reset();
    self.facts_to_add.reset();
    self.item_bindings.reset();
    self.id_instance_bindings.reset();
    
    const variable = .{ .name = "session", .kind = .{ .builtin = .{ .session = std.crypto.random.int(u64) } } };
    _ = try self.addVariablesToContext(&.{variable}, 0);
    self.id_instance_seed = std.crypto.random.int(u32);
}

pub fn init(allocator: std.mem.Allocator, derive: *Derive, preprocessor: *Preprocessor) !RenderContext {
    return .{
        .derive = derive,
        .saves = try Saves.alloc(allocator),
        .deletes = try Deletes.alloc(allocator),
        .variables = try Variables.alloc(allocator),
        .query_render_contexts = try QueryRenderContexts.alloc(allocator),
        .facts_to_add = try FactsToAdd.alloc(allocator),
        .item_bindings = try ItemBindings.alloc(allocator),
        .id_instance_bindings = try IdInstanceBindings.alloc(allocator),
        .preprocessor = preprocessor,
    };
}
