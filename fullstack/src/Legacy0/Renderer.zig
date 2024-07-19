const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");
const payload = @import("./payload.zig");
const html = @import("./Syntax/html.zig");
const expr = @import("./Syntax/expr.zig");
const Parser = @import("./Parser.zig");
const RenderContext = @import("./RenderContext.zig");
const Eval = @import("./Eval.zig");
const optToOpt = Parser.optToOpt;
const Optional = Parser.Optional;
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const emptyBuiltinString = Preprocessor.emptyBuiltinString;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const IdInstanceState = RenderContext.IdInstanceState;

pub const payload_buffer_size = payload.payloadBufferSize(RenderPayload);

pub const RenderPayload = struct {
    diffs: DoubleSlice(Element, 1024 * 32),
    attributes: DoubleSlice(ElementAttribute, 1024),
    free_texts: DoubleSlice(FreeText, 1024),
    save_actions: DoubleSlice(SaveAction, 1024),
    delete_actions: DoubleSlice(DeleteAction, 1024),
};

xflow_file: Syntax.XFlowFile,

payload_buffer: []u8,
render_payload: RenderPayload,

const Renderer = @This();

pub const ElementAttribute = struct {
    parent_id: u32 = 0,
    name: [32]u8 = [_]u8{0} ** 32,
    value: [32]u8 = [_]u8{0} ** 32,
};

pub const Element = struct {
    id: u32 = 0,
    parent_id: u32 = 0,
    element_name: [32]u8 = [_]u8{0} ** 32,
    after: bool = false,
};

pub const FreeText = struct {
    parent_id: u32 = 0,
    value: BuiltinString = emptyBuiltinString(),
};

pub const SaveAction = struct {
    parent_id: u32 = 0,
    render_context_save_index: u32 = 0,
};

pub const DeleteAction = struct {
    parent_id: u32 = 0,
    render_context_delete_index: u32 = 0,
};

pub const Action = enum {
    save,
    delete,
};

pub const ActionPayload = struct {
    action: Action,
    action_index: u32,
    input: BuiltinString = emptyBuiltinString(),
};

fn addSave(self: *Renderer, var_context: usize, save_expr: expr.SaveExpr, parent_id: u32, render_context: *RenderContext, id_instance_state: IdInstanceState) !void {
    const saves_used = render_context.saves.used;
    const save = try render_context.saves.create();
    save.* = .{ .expr = save_expr.ptr, .var_context = var_context, .id_instance_state = id_instance_state };

    const save_action = try self.render_payload.save_actions.create();
    save_action.* = .{
        .parent_id = parent_id,
        .render_context_save_index = @intCast(saves_used),
    };
}

fn addDelete(self: *Renderer, var_context: usize, delete_expr: expr.DeleteExpr, parent_id: u32, render_context: *RenderContext, id_instance_state: IdInstanceState) !void {
    const deletes_used = render_context.deletes.used;
    const delete = try render_context.deletes.create();
    delete.* = .{ .expr = delete_expr.ptr, .var_context = var_context, .id_instance_state = id_instance_state };

    const delete_action = try self.render_payload.delete_actions.create();
    delete_action.* = .{
        .parent_id = parent_id,
        .render_context_delete_index = deletes_used,
    };
}

fn pushAttribute(self: *Renderer, parent_id: u32, name: []const u8, value: []const u8) !void {
    const new_attribute = try self.render_payload.attributes.create();
    new_attribute.* = .{};
    new_attribute.parent_id = parent_id;

    std.mem.copyForwards(u8, &new_attribute.name, name);
    std.mem.copyForwards(u8, &new_attribute.value, value);
}

fn pushFreeText(self: *Renderer, parent_id: u32, builtin_string: BuiltinString) !void {
    var new_free_text = try self.render_payload.free_texts.create();
    new_free_text.parent_id = parent_id;
    new_free_text.value = builtin_string;
}

fn pushElement(self: *Renderer, parent_id: u32, element_name: []const u8, after: bool, render_context: *RenderContext) !void {
    render_context.current_element += 1;

    var diff = try self.render_payload.diffs.create();
    diff.* = .{};
    diff.parent_id = parent_id;
    diff.id = render_context.current_element;
    diff.after = after;
    std.mem.copyForwards(u8, &diff.element_name, element_name);
}

fn pushValue(self: *Renderer, render_context: *RenderContext, parent_id: u32, var_context: usize, value: expr.Value, id_instance_state: IdInstanceState) !void {
    const evaluated = try Eval.evaluateValue(render_context, var_context, value, id_instance_state);
    switch (evaluated.builtin) {
        .html => return error.HtmlValuesNotSupportedYet,
        .string => |str| {
            try self.pushFreeText(parent_id, str);
        },
        .id => |id| {
            var buffer: BuiltinString = undefined;
            _ = try std.fmt.bufPrint(&buffer, "{}\x00", .{id});
            try self.pushFreeText(parent_id, buffer);
        },
        .session => |session| {
            var buffer: BuiltinString = undefined;
            _ = try std.fmt.bufPrint(&buffer, "{}\x00", .{session});
            try self.pushFreeText(parent_id, buffer);
        },
    }
}

pub fn renderForLoop(self: *Renderer, render_context: *RenderContext, for_expr_ptr: *const expr.ForExprPtr, element_name: []const u8, parent_id: u32, children: []*const html.HTML, after: bool, id_instance_state: IdInstanceState) !void {
    for (render_context.query_render_contexts.slicedBuffer(), 0..) |inner_var_context, loop_item| {
        const new_id_instance_state = try id_instance_state.updateState(.{ for_expr_ptr.loop_var.term_value.?, loop_item });

        const loop_parent_id = render_context.current_element + 1;
        try self.pushElement(parent_id, element_name, after, render_context);

        for (children) |child| {
            try self.renderHtml(child.*, render_context, loop_parent_id, inner_var_context, new_id_instance_state);
        }
    }
}

fn renderElement(self: *Renderer, element_name: []const u8, render_context: *RenderContext, parent_id: u32, old_var_context: usize, outer_attributes: Optional([]html.Attribute), children: []*const html.HTML, id_instance_state: IdInstanceState) !void {
    var var_context = old_var_context;

    const new_parent_id = render_context.current_element + 1;

    var for_attribute: ?expr.ForExpr = null;
    var bind_attribute: ?expr.BindExpr = null;

    if (optToOpt(outer_attributes)) |attributes| {
        for (attributes) |attribute| {
            switch (attribute) {
                .basic => |basic| {
                    const name = basic.name.term_value.?;
                    var value: []const u8 = "";

                    if (optToOpt(basic.eq_value)) |eq_value| {
                        value = eq_value.value.term_value.?;
                    }

                    try self.pushAttribute(new_parent_id, name, value);
                },
                .keyword => |keyword| {
                    switch (keyword) {
                        .save_attr => |save_attribute| {
                            try self.addSave(var_context, save_attribute.bind_expr, new_parent_id, render_context, id_instance_state);
                        },
                        .delete_attr => |delete_attribute| {
                            try self.addDelete(var_context, delete_attribute.bind_expr, new_parent_id, render_context, id_instance_state);
                        },
                        .bind_attr => |inner_bind_attribute| {
                            bind_attribute = inner_bind_attribute.bind_expr;
                        },
                        .for_attr => |inner_for_attribute| {
                            for_attribute = inner_for_attribute.bind_expr;
                        },
                        .init_attr => |init_attribute| {
                            for (init_attribute.bind_expr.sep_items) |init_as| {
                                const value = try Eval.evaluateValue(render_context, var_context, init_as.value, id_instance_state);
                                const new_var = .{
                                    .name = init_as.var_name.term_value.?,
                                    .kind = value,
                                };
                                var_context = try render_context.addVariablesToContext(&.{new_var}, var_context);
                            }
                        },
                    }
                },
            }
        }
    }

    if (for_attribute) |inner_for_attribute| {
        try Eval.loadQueryToVarContexts(render_context, var_context, inner_for_attribute.ptr, id_instance_state);

        try render_context.rendered_for_exprs.append(.{
            .for_expr = inner_for_attribute.ptr,
            .parent_id = parent_id,
            .var_context = var_context,
            .id_instance_state = id_instance_state,
            .element_name = element_name,
            .children = children,
            .current_element = render_context.current_element,
            .super_id = render_context.super_id,
        });

        try self.renderForLoop(render_context, inner_for_attribute.ptr, element_name, parent_id, children, false, id_instance_state);
    } else {
        try self.pushElement(parent_id, element_name, false, render_context);

        if (bind_attribute) |inner_bind_attribute| {
            try self.pushValue(render_context, new_parent_id, var_context, inner_bind_attribute, id_instance_state);
        } else {
            for (children) |child| {
                try self.renderHtml(child.*, render_context, new_parent_id, var_context, id_instance_state);
            }
        }
    }

    render_context.super_id = new_parent_id;
}

const RenderHtmlErrors = error{
    OutOfMemory,
    NoSpaceLeft,
    DoubleSliceOutOfMemory,
    OnlyGenIdFunctionWithNoArgsSupported,
    OnlyGenIdFunctionSupported,
    VariableHasTooManyProperties,
    VariableNotFound,
    HtmlValuesNotSupportedYet,
    ItemVariablesNotHandled,
};

fn renderHtml(self: *Renderer, inner_html: html.HTML, render_context: *RenderContext, parent_id: u32, var_context: usize, id_instance_state: IdInstanceState) RenderHtmlErrors!void {
    switch (inner_html) {
        .immediate_el => |immediate_el| {
            const element_name = immediate_el.name.term_value.?;
            const children: []*const html.HTML = &.{};
            try self.renderElement(element_name, render_context, parent_id, var_context, immediate_el.attributes, children, id_instance_state);
        },
        .delayed_el => |delayed_el| {
            const element_name = delayed_el.B_match_open.term_value.?;
            try self.renderElement(element_name, render_context, parent_id, var_context, delayed_el.attributes, delayed_el.children, id_instance_state);
        },
        .quoted_text => |quoted_text| {
            const new_builtin_string: BuiltinString = copyIntoBuiltinString(quoted_text.term_value.?);
            try self.pushFreeText(parent_id, new_builtin_string);
        },
        .embedded_value => |embedded_value| {
            try self.pushValue(render_context, parent_id, var_context, embedded_value.value, id_instance_state);
        },
        else => {},
    }
}

pub fn render(self: *Renderer, template_name: []const u8, context: *Server.Context) ![]u8 {
    self.render_payload.diffs.reset();
    self.render_payload.attributes.reset();
    self.render_payload.free_texts.reset();
    self.render_payload.save_actions.reset();
    self.render_payload.delete_actions.reset();

    var template: ?Syntax.Template = null;

    context.render_context.id_instances.reset();
    // context.render_context.id_instance_bindings.reset();
    // context.render_context.id_instance_binding_contexts_used = 0;

    const id_instance_state = try IdInstanceState.create(&context.render_context);

    for (self.xflow_file.definitions) |definition| {
        switch (definition) {
            .template => |inner_template| {
                if (std.mem.eql(u8, inner_template.name.term_value.?, template_name)) {
                    template = inner_template;
                    break;
                }
            },
            .rule => {},
        }
    }

    if (template) |inner_template| {
        // const id_instance_state = .{
        //     .hash_state = context.render_context.id_instance_seed,
        //     .context = 0,
        // };
        // context.render_context.id_instance_binding_contexts_used += 1;
        self.renderHtml(inner_template.html, &context.render_context, 0, 0, id_instance_state) catch |err| {
            std.debug.print("rendering html failed: {}\n", .{err});
            return error.RenderingFailed;
        };
        return payload.serialize(RenderPayload, self.render_payload, self.payload_buffer);
    } else {
        std.log.warn("Invalid template name: {s}\n", .{template_name});
        return error.InvalidTemplateName;
    }
}

pub fn updateChangedForLoops(self: *Renderer, context: *Server.Context, inner_payload: []const u8) ![]const u8 {
    self.render_payload.diffs.reset();
    self.render_payload.attributes.reset();
    self.render_payload.free_texts.reset();

    try context.render_context.updateFactsFromPayload(inner_payload, self);

    return payload.serialize(RenderPayload, self.render_payload, self.payload_buffer);
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile) !Renderer {
    const payload_buffer = try allocator.alloc(u8, payload_buffer_size);

    return .{
        .xflow_file = xflow_file,
        .render_payload = try payload.initPayload(allocator, RenderPayload),
        .payload_buffer = payload_buffer,
    };
}

test "RenderPayload to bytes and back" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var render_payload = try payload.initPayload(alloc, RenderPayload);
    render_payload.diffs.buffer[0].parent_id = 399;
    render_payload.attributes.buffer[3].parent_id = 28;
    render_payload.diffs.used = 2;
    render_payload.attributes.used = 4;

    const payload_buffer = try alloc.alloc(u8, payload_buffer_size);
    const bytes = payload.serialize(RenderPayload, render_payload, payload_buffer);
    const deserialized_payload = payload.deserialize(RenderPayload, bytes);

    try testing.expectEqual(2, deserialized_payload.diffs.used);
    try testing.expectEqual(4, deserialized_payload.attributes.used);

    try testing.expectEqual(399, deserialized_payload.diffs.buffer[0].parent_id);
    try testing.expectEqual(28, deserialized_payload.attributes.buffer[3].parent_id);
}
