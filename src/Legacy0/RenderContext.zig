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
const html = @import("./Syntax/html.zig");

const Saves = DoubleSlice(Save, 1024);
const Deletes = DoubleSlice(Delete, 1024);
const Variables = DoubleSlice(Variable, 1024);
const QueryRenderContexts = DoubleSlice(usize, 1024);
const FactsToAdd = DoubleSlice(Derive.FieldAndValue, 128);
const ItemBindings = DoubleSlice(Derive.Binding, 1024);
const IdInstances = DoubleSlice(IdInstance, 1024);
const UniqueForLoops = DoubleSlice(*const expr.ForExprPtr, 1024);
const RenderedForExprs = DoubleSlice(RenderedForExpr, 1024);

derive: *Derive,
preprocessor: *Preprocessor,
saves: Saves,
deletes: Deletes,
variables: Variables,
item_bindings: ItemBindings,
query_render_contexts: QueryRenderContexts,
facts_to_add: FactsToAdd,
id_instances: IdInstances,
unique_for_loops: UniqueForLoops,
current_element: u32 = 0,
variable_contexts_used: usize = 0,
id_instance_seed: u32 = 0,
rendered_for_exprs: RenderedForExprs,
super_id: u32 = 0,
prev_unique_derivations: Derive.UniqueDerivations,

pub const RenderedForExpr = struct {
    parent_id: u32,
    for_expr: *const expr.ForExprPtr,
    var_context: usize,
    id_instance_state: IdInstanceState,
    element_name: []const u8,
    children: []*const html.HTML,
    current_element: u32,
    super_id: u32,
};

pub const IdInstance = struct {
    name: []const u8,
    hash_state: u32,
};

pub const IdInstanceState = struct {
    hash_state: u32,

    pub fn create(render_context: *RenderContext) !IdInstanceState {

        // id instances only used by a single save are always random

        const single_save_id_instances = render_context.preprocessor.single_save_id_instances;

        for (single_save_id_instances.items) |instance_name| {
            try render_context.id_instances.append(.{
                .name = instance_name,
                .hash_state = std.crypto.random.int(u32),
            });
        }

        return .{
            .hash_state = render_context.id_instance_seed,
        };
    }

    pub fn reloadSingleSave(render_context: *RenderContext) !void {
        for (render_context.id_instances.slicedBuffer()) |*id_instance| {
            for (render_context.preprocessor.single_save_id_instances.items) |instance_name| {
                if (std.mem.eql(u8, id_instance.name, instance_name)) {
                    id_instance.hash_state = std.crypto.random.int(u32);
                }
            }
        }
    }

    pub fn updateState(self: IdInstanceState, additional_hash_state: anytype) !IdInstanceState {
        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, additional_hash_state, .Deep);

        return .{
            .hash_state = @truncate(hasher.final()),
        };
    }

    pub fn getExistingOrAdd(self: IdInstanceState, render_context: *RenderContext, name: []const u8) !u32 {
        for (render_context.id_instances.slicedBuffer()) |id_instance| {
            if (std.mem.eql(u8, name, id_instance.name)) {
                return id_instance.hash_state;
            }
        }

        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, name, .Deep);
        const new_hash_state: u32 = @truncate(hasher.final());

        try render_context.id_instances.append(.{
            .name = name,
            .hash_state = new_hash_state,
        });

        return new_hash_state;
    }
};

pub const Save = struct {
    var_context: usize = 0,
    id_instance_state: IdInstanceState,
    expr: *const expr.SaveExprPtr,
};

pub const Delete = struct {
    var_context: usize = 0,
    id_instance_state: IdInstanceState,
    expr: *const expr.DeleteExprPtr,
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
    for (self.variables.slicedBuffer()) |variable| {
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

pub fn updateAffectedForLoops(self: *RenderContext, renderer: *Renderer, action: Preprocessor.AssociatedAction) !void {
    self.unique_for_loops.reset();

    outer: for (self.preprocessor.for_loop_associated_actions.items) |associated_action| {
        if (std.meta.eql(associated_action.action, action)) {
            for (self.unique_for_loops.slicedBuffer()) |existing_for_loop| {
                if (existing_for_loop == associated_action.for_expr) {
                    continue :outer;
                }
            }

            try self.unique_for_loops.append(associated_action.for_expr);
        }
    }

    for (self.unique_for_loops.slicedBuffer()) |for_loop| {
        for (self.rendered_for_exprs.slicedBuffer()) |rendered| {
            if (for_loop == rendered.for_expr) {
                try Eval.loadQueryToVarContexts(self, rendered.var_context, for_loop, rendered.id_instance_state);

                var inner_parent_id = rendered.super_id;
                var after = true;
                if (rendered.parent_id > rendered.super_id) {
                    inner_parent_id = rendered.parent_id;
                    after = false;
                }

                std.debug.print("parent id {} - super id {} - actual {} - after {}\n", .{ rendered.parent_id, rendered.super_id, inner_parent_id, after });

                try renderer.renderForLoop(self, rendered.for_expr, rendered.element_name, inner_parent_id, rendered.children, after, rendered.id_instance_state);
            }
        }
    }
}

pub fn updateFactsFromPayload(self: *RenderContext, payload: []const u8, renderer: *Renderer) !void {
    const deserialized = std.mem.bytesToValue(Renderer.ActionPayload, payload);

    switch (deserialized.action) {
        .save => {
            const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);

            if (deserialized.action_index >= self.saves.used) {
                std.log.warn("Save index out of range: actual = {}, max = {}\n", .{ deserialized.action_index, self.saves.used });
            } else {
                const save = self.saves.buffer[deserialized.action_index];
                try IdInstanceState.reloadSingleSave(self);

                try Eval.addFactsFromSaves(self, save.var_context, input, save.expr, save.id_instance_state);
                try self.updateAffectedForLoops(renderer, .{ .save_expr = save.expr });
            }
        },
        .delete => {
            const delete = self.deletes.buffer[deserialized.action_index];
            try Eval.removeFactsFromDelete(self, delete.var_context, delete.expr, delete.id_instance_state);
            try self.updateAffectedForLoops(renderer, .{ .delete_expr = delete.expr });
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
    self.id_instances.reset();
    self.unique_for_loops.reset();
    self.rendered_for_exprs.reset();

    self.variable_contexts_used = 0;
    self.current_element = 0;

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
        .id_instances = try IdInstances.alloc(allocator),
        .unique_for_loops = try UniqueForLoops.alloc(allocator),
        .rendered_for_exprs = try RenderedForExprs.alloc(allocator),
        .prev_unique_derivations = try Derive.UniqueDerivations.alloc(allocator),
        .preprocessor = preprocessor,
    };
}
