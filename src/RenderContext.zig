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
const IdInstanceSupply = DoubleSlice(IdInstance, 1024);

derive: *Derive,
preprocessor: *Preprocessor,
saves: Saves,
deletes: Deletes,
variables: Variables,
item_bindings: ItemBindings,
query_render_contexts: QueryRenderContexts,
facts_to_add: FactsToAdd,
id_instance_supply: IdInstanceSupply,
current_element: u32 = 0,
variable_contexts_used: usize = 0,
id_instance_seed: u32 = 0,
id_instance_saves: u32 = 0,

pub const IdInstance = struct {
    name: []const u8,
    hash_state: u32,
    used_by_save0: ?u32,
    used_by_save1: ?u32,
};

pub const IdInstanceState = struct {
    hash_state: u32,
    id_instance_range: IdInstanceSupply.Range,
    inside_save: ?u32,

    pub fn create(hash_state: u32) IdInstanceState {
        return .{
            .hash_state = hash_state,
            .id_instance_range = IdInstanceSupply.empty_range,
            .inside_save = null,
        };
    }

    pub fn enterSave(self: IdInstanceState, render_context: *RenderContext) !IdInstanceState {
        const save_index = render_context.id_instance_saves;
        render_context.id_instance_saves += 1;
        return .{
            .hash_state = self.hash_state,
            .id_instance_range = self.id_instance_range,
            .inside_save = save_index,
        };
    }

    pub fn updateState(self: IdInstanceState, additional_hash_state: anytype) !IdInstanceState {
        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, additional_hash_state, .Deep);

        return .{
            .hash_state = @truncate(hasher.final()),
            .id_instance_range = self.id_instance_range,
            .inside_save = null,
        };
    }

    pub fn reloadUsedBySingleSave(self: *IdInstanceState, render_context: *RenderContext) !void {
        _ = self;
        _ = render_context;
    }

    pub fn addIdInstance(self: *IdInstanceState, render_context: *RenderContext, name: []const u8) !u32 {
        const create_clone_id_instances = try render_context.id_instance_supply.createCloneRange(self.id_instance_range);

        var hasher = std.hash.Wyhash.init(self.hash_state);
        std.hash.autoHashStrat(&hasher, name, .Deep);

        const hash_state: u32 = @truncate(hasher.final());

        create_clone_id_instances.new_item.* = .{
            .name = name,
            .hash_state = hash_state,
            .used_by_save0 = self.inside_save,
            .used_by_save1 = null,
        };
        self.id_instance_range = create_clone_id_instances.range;
        return hash_state;
    }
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

pub fn recieveActionPayload(self: *RenderContext, payload: []const u8) void {
    const deserialized = std.mem.bytesToValue(Renderer.ActionPayload, payload);

    switch (deserialized.action) {
        .save => {
            const input = std.mem.sliceTo(@as([]const u8, @ptrCast(&deserialized.input)), 0);

            if (deserialized.action_index >= self.saves.used) {
                std.log.warn("Save index out of range: actual = {}, max = {}\n", .{ deserialized.action_index, self.saves.used });
            } else {
                const save = self.saves.buffer[deserialized.action_index];

                @constCast(&save.id_instance_state).reloadUsedBySingleSave(self) catch |err| {
                    std.log.warn("reloadUsedBySingleSave error: {}\n", .{err});
                };

                Eval.addFactsFromSaves(self, save.var_context, input, save.expr, @constCast(&save.id_instance_state)) catch |eval_error| {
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
    // self.id_instance_bindings.reset();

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
        .id_instance_supply = try IdInstanceSupply.alloc(allocator),
        .preprocessor = preprocessor,
    };
}
