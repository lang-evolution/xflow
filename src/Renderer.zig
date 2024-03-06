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
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const emptyBuiltinString = Preprocessor.emptyBuiltinString;
const double_slice = @import("./double_slice.zig");
const DoubleSlice = double_slice.DoubleSlice;

const DiffsDoubleSlice = DoubleSlice(Element, 1024 * 32);

const max_attributes = 1024;
const max_free_texts = 1024;
const max_save_actions = 1024;

pub const payload_buffer_size = @sizeOf(payload.PayloadHeader(RenderPayload)) + @sizeOf(Element) * DiffsDoubleSlice.max_used() +
    @sizeOf(ElementAttribute) * max_attributes + @sizeOf(FreeText) * max_free_texts;

pub const RenderPayload = struct {
    diffs: DiffsDoubleSlice,
    attributes: struct {
        buffer: []align(1) ElementAttribute,
        used_items: u32,
    },
    free_texts: struct {
        buffer: []align(1) FreeText,
        used_items: u32,
    },
    save_actions: struct {
        buffer: []align(1) SaveAction,
        used_items: u32,
    },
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
};

pub const FreeText = struct {
    parent_id: u32 = 0,
    value: BuiltinString = emptyBuiltinString(),
};

pub const SaveAction = struct {
    parent_id: u32 = 0,
    render_context_save_index: u32 = 0,
};

pub const SavePayload = struct {
    input: BuiltinString = emptyBuiltinString(),
    render_context_save_index: u32 = 0,
};

fn addSave(self: *Renderer, var_context: usize, save_expr: expr.SaveExpr, parent_id: u32, render_context: *RenderContext) void {
    render_context.saves[render_context.saves_used] = .{ .expr = save_expr, .var_context = var_context };

    self.render_payload.save_actions.buffer[self.render_payload.save_actions.used_items] = .{
        .parent_id = parent_id,
        .render_context_save_index = @intCast(render_context.saves_used),
    };
    self.render_payload.save_actions.used_items += 1;

    render_context.saves_used += 1;
}

fn pushAttribute(self: *Renderer, parent_id: u32, name: []const u8, value: []const u8) void {
    const new_attribute = &self.render_payload.attributes.buffer[self.render_payload.attributes.used_items];
    new_attribute.parent_id = parent_id;

    std.mem.copyForwards(u8, &new_attribute.name, name);
    std.mem.copyForwards(u8, &new_attribute.value, value);

    self.render_payload.attributes.used_items += 1;
}

fn renderAttributes(self: *Renderer, attribute_option: Parser.Optional([]html.Attribute), parent_id: u32, render_context: *RenderContext, var_context: usize) void {
    switch (attribute_option) {
        .some => |attributes| {
            for (attributes) |attribute| {
                switch (attribute) {
                    .basic => |basic| {
                        const name = basic.name.term_value.?;
                        var value: []const u8 = "";
                        switch (basic.eq_value) {
                            .some => |eq_value| {
                                value = eq_value.value.term_value.?;
                            },
                            else => {},
                        }

                        self.pushAttribute(parent_id, name, value);
                    },
                    .keyword => |keyword| {
                        switch (keyword) {
                            .save_attr => |save_attr| {
                                self.addSave(var_context, save_attr.bind_expr, parent_id, render_context);
                            },
                            else => {},
                        }
                    },
                }
            }
        },
        .none => {},
    }
}

fn pushFreeText(self: *Renderer, parent_id: u32, builtin_string: BuiltinString) void {
    const new_free_text = &self.render_payload.free_texts.buffer[self.render_payload.free_texts.used_items];
    new_free_text.parent_id = parent_id;
    new_free_text.value = builtin_string;

    self.render_payload.free_texts.used_items += 1;
}

fn pushElement(self: *Renderer, parent_id: u32, element_name: []const u8, render_context: *RenderContext) void {
    render_context.current_element += 1;

    const diff = &self.render_payload.diffs.buffer[self.render_payload.diffs.used_items];
    diff.parent_id = parent_id;
    diff.id = render_context.current_element;
    std.mem.copyForwards(u8, &diff.element_name, element_name);
    self.render_payload.diffs.used_items += 1;
}

fn pushValue(self: *Renderer, render_context: *RenderContext, parent_id: u32, var_context: usize, value: expr.Value) !void {
    switch (try Eval.evaluateValue(render_context, var_context, value)) {
        .html => return error.HtmlValuesNotSupportedYet,
        .string => |str| {
            self.pushFreeText(parent_id, str);
        },
        .id => |id| {
            var buffer: BuiltinString = undefined;
            _ = try std.fmt.bufPrint(&buffer, "{}", .{id});
            self.pushFreeText(parent_id, buffer);
        },
        .session => |session| {
            var buffer: BuiltinString = undefined;
            _ = try std.fmt.bufPrint(&buffer, "{}", .{session});
            self.pushFreeText(parent_id, buffer);
        },
    }
}

fn renderHtml(self: *Renderer, inner_html: html.HTML, render_context: *RenderContext, parent_id: u32, old_var_context: usize) !void {

    var var_context = old_var_context;
    
    switch (inner_html) {
        .immediate_el => |immediate_el| {
            const element_name = immediate_el.name.term_value.?;
            self.pushElement(parent_id, element_name, render_context);
            self.renderAttributes(immediate_el.attributes, render_context.current_element, render_context, var_context);
        },
        .delayed_el => |delayed_el| {
            const element_name = delayed_el.B_match_open.term_value.?;
            self.pushElement(parent_id, element_name, render_context);
            self.renderAttributes(delayed_el.attributes, render_context.current_element, render_context, var_context);

            var for_attribute: ?expr.ForExpr = null;
            var bind_attribute: ?expr.BindExpr = null;

            if (optToOpt(delayed_el.attributes)) |attributes| {
                for (attributes) |attribute| {
                    switch (attribute) {
                        .keyword => |keyword| {
                            switch (keyword) {
                                .bind_attr => |inner_bind_attribute| {
                                    bind_attribute = inner_bind_attribute.bind_expr;
                                },
                                .for_attr => |inner_for_attribute| {
                                    for_attribute = inner_for_attribute.bind_expr;
                                },
                                .init_attr => |init_attribute| {
                                    for (init_attribute.bind_expr.sep_items) |init_as| {
                                        const value = try Eval.evaluateValue(render_context, var_context, init_as.value);
                                        const new_var = .{
                                            .name = init_as.var_name.term_value.?,
                                            .value = value,
                                        };
                                        var_context = render_context.addVariablesToContext(&.{new_var}, var_context);
                                    }
                                },
                                else => {},
                            }
                        },
                        else => {},
                    }
                }
            }
            const new_parent_id = render_context.current_element;

            if (bind_attribute) |inner_bind_attribute| {
                try self.pushValue(render_context, new_parent_id, var_context, inner_bind_attribute);
            } else {
                for (delayed_el.children) |child| {
                    try self.renderHtml(child.*, render_context, new_parent_id, var_context);
                }
            }
        },
        .quoted_text => |quoted_text| {
            const new_builtin_string : BuiltinString  = undefined;
            copyIntoBuiltinString(new_builtin_string, quoted_text.term_value.?);
            self.pushFreeText(parent_id, new_builtin_string);
        },
        .embedded_value => |embedded_value| {
            try self.pushValue(render_context, parent_id, var_context, embedded_value.value);
        },
        else => {},
    }
}

pub fn render(self: *Renderer, template_name: []const u8, context: *Server.Context) []u8 {
    self.render_payload.diffs.used_items = 0;
    self.render_payload.attributes.used_items = 0;
    self.render_payload.free_texts.used_items = 0;
    self.render_payload.save_actions.used_items = 0;

    context.render_context.onUsed();

    var template: ?Syntax.Template = null;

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
        self.renderHtml(inner_template.html, &context.render_context, 0, 0) catch |err| {
            std.debug.print("rendering html failed: {}", .{err});
        };
        return payload.serialize(RenderPayload, self.render_payload, self.payload_buffer);
    } else {
        std.log.warn("Invalid template name: {s}", .{template_name});
        return &.{};
    }
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile) Renderer {
    const diffs = allocator.alloc(Element, max_diffs) catch unreachable;
    @memset(diffs, .{});
    const attributes = allocator.alloc(ElementAttribute, max_attributes) catch unreachable;
    @memset(attributes, .{});
    const free_texts = allocator.alloc(FreeText, max_free_texts) catch unreachable;
    @memset(free_texts, .{});
    const save_actions = allocator.alloc(SaveAction, max_save_actions) catch unreachable;
    @memset(save_actions, .{});

    const payload_buffer = allocator.alloc(u8, payload_buffer_size) catch unreachable;

    return .{
        .xflow_file = xflow_file,
        .render_payload = .{
            .diffs = .{
                .buffer = diffs,
                .used_items = 0,
            },
            .attributes = .{
                .buffer = attributes,
                .used_items = 0,
            },
            .free_texts = .{
                .buffer = free_texts,
                .used_items = 0,
            },
            .save_actions = .{
                .buffer = save_actions,
                .used_items = 0,
            },
        },
        .payload_buffer = payload_buffer,
    };
}

test "RenderPayload to bytes and back" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const diffs = alloc.alloc(Element, max_diffs) catch unreachable;
    @memset(diffs, .{});
    const attributes = alloc.alloc(ElementAttribute, max_attributes) catch unreachable;
    @memset(attributes, .{});
    const free_texts = alloc.alloc(FreeText, max_free_texts) catch unreachable;
    @memset(free_texts, .{});
    const save_actions = alloc.alloc(SaveAction, max_save_actions) catch unreachable;
    @memset(save_actions, .{});

    diffs[0].parent_id = 399;
    attributes[3].parent_id = 28;

    const render_payload = .{
        .diffs = .{
            .buffer = diffs,
            .used_items = 2,
        },
        .attributes = .{
            .buffer = attributes,
            .used_items = 4,
        },
        .free_texts = .{
            .buffer = free_texts,
            .used_items = 0,
        },
        .save_actions = .{
            .buffer = save_actions,
            .used_items = 0,
        },
    };

    const payload_buffer = alloc.alloc(u8, payload_buffer_size) catch unreachable;
    const bytes = payload.serialize(RenderPayload, render_payload, payload_buffer);
    const deserialized_payload = payload.deserialize(RenderPayload, bytes);

    try testing.expectEqual(deserialized_payload.diffs.used_items, 2);
    try testing.expectEqual(deserialized_payload.attributes.used_items, 4);

    try testing.expectEqual(deserialized_payload.diffs.buffer[0].parent_id, 399);
    try testing.expectEqual(deserialized_payload.attributes.buffer[3].parent_id, 28);
}
