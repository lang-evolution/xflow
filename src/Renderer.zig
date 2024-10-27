const std = @import("std");
const Reporter = @import("./Reporter.zig");
const Evaluator = @import("./Evaluator.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Server = @import("./Server.zig");
const Parser = @import("./Parser.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const html = @import("./Syntax/html.zig");
const rule = @import("./Syntax/rule.zig");
const template = @import("./Syntax/template.zig");
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const Namespace = Preprocessor.Namespace;
const Namespaced = Preprocessor.Namespaced;
const VarContext = Evaluator.VarContext;
const Variable = Evaluator.Variable;

const max_elements = 512;
const max_ancestor_depth = 16;
const max_variables = 1024;
const max_html_vars = 1024;
const max_saves = 1024 * 8;
const max_save_params = 32;

const Renderer = @This();
pub const DOMItems = DoubleSlice(DOMItem, max_elements);
pub const StoredSaves = DoubleSlice(StoredSave, max_saves);
pub const HtmlVars = DoubleSlice(Ancestors, max_html_vars);
pub const SaveParams = DoubleSlice(SaveParam, max_save_params);

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,
imported_items: []const Importer.ImportedItem,
dom_items: DOMItems,
stored_saves: StoredSaves,
html_vars: HtmlVars,

pub const Ancestors = [max_ancestor_depth]u32;

pub const SaveParam = union(enum) {
    fixed_input: Preprocessor.BuiltinValue,
    input_from_frontend: Preprocessor.BuiltinValueType,
};

pub const StoredSave = struct {
    ancestors: Ancestors,
    id: u32,

    session_id: u64,
    body_clause_hash: u64,
    params: SaveParams,
    active: bool,
};

pub const DOMElement = struct {
    name: BuiltinString,
};

pub const DOMPropOrAttribute = struct {
    key: BuiltinString,
    value: BuiltinString,
    prop_or_attribute: enum {
        Prop,
        Attribute,
    },
};

pub const DOMText = struct {
    value: BuiltinString,
};

pub const DOMSaveIndex = u32;

pub const DOMItemVariant = union(enum) {
    element: DOMElement,
    prop_or_attribute: DOMPropOrAttribute,
    text: DOMText,
    save: DOMSaveIndex,
};

pub const DOMItem = struct {
    ancestors: Ancestors,
    id: u32,
    item_variant: DOMItemVariant,
};

pub fn genAncestors(outer_ancestors: []const u32) [max_ancestor_depth]u32 {
    var ancestors: [max_ancestor_depth]u32 = undefined;
    @memset(&ancestors, 0);
    for (0..@min(max_ancestor_depth, outer_ancestors.len)) |ancestor_index| {
        ancestors[ancestor_index] = outer_ancestors[ancestor_index];
    }
    return ancestors;
}

pub fn incrementAncestors(new: u32, existing: Ancestors) !Ancestors {
    var result = existing;
    var found_zero = false;
    for (0..result.len) |index| {
        if (result[index] == 0) {
            result[index] = new;
            found_zero = true;
            break;
        }
    }

    if (!found_zero) {
        return error.AncestorsTooDeep;
    }

    return result;
}

pub fn renderTemplate(self: *Renderer, namespace: Namespace, session: Server.Session, inner_template: template.Template, ancestors: Ancestors, var_context: *VarContext) !void {
    try self.renderHtml(namespace, session, inner_template.html, ancestors, 2, var_context);
}

pub fn hashNamespacedBodyClause(namespaced_body_clause: Namespaced(rule.BodyClause)) u64 {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    sip_hash.update(std.mem.asBytes(&namespaced_body_clause.namespace.hash));
    for (namespaced_body_clause.value.namespaced_ident.sep_items) |sep_item| {
        sip_hash.update(sep_item.term_value.?);
    }

    return sip_hash.finalInt();
}

pub fn renderAttribute(self: *Renderer, namespace: Namespace, session: Server.Session, attribute: html.Attribute, ancestors: Ancestors, descendant: u32) !void {
    switch (attribute) {
        .basic => |basic| {
            var value: []const u8 = "";
            if (Parser.optToOpt(basic.eq_value)) |eq_value| {
                switch (eq_value.value) {
                    .text => |text| {
                        value = text.term_value.?;
                    },
                    .value => |embedded_value| {
                        _ = embedded_value;
                    },
                }
            }

            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = descendant,
                .item_variant = .{
                    .prop_or_attribute = .{
                        .key = copyIntoBuiltinString(basic.name.term_value.?),
                        .value = copyIntoBuiltinString(value),
                        .prop_or_attribute = .Attribute,
                    },
                },
            });
        },
        .keyword => |keyword| {
            switch (keyword) {
                .save_attr => |save_attr| {
                    for (save_attr.bind_expr.ptr.sep_items) |save_expr_str| {
                        const save_expr = save_expr_str.str;

                        const namespaced_body_clause = try self.preprocessor.namespacedIdentifierMatchesDeclaration(
                            rule.BodyClause,
                            namespace,
                            save_expr.namespaced_id,
                        );

                        const stored_save = try self.stored_saves.create();
                        stored_save.ancestors = ancestors;
                        stored_save.id = descendant;
                        stored_save.session_id = session.id;
                        stored_save.body_clause_hash = hashNamespacedBodyClause(namespaced_body_clause);
                        stored_save.params.reset();
                        stored_save.active = true;

                        try self.dom_items.append(.{
                            .ancestors = ancestors,
                            .id = descendant,
                            .item_variant = .{ .save = self.stored_saves.used - 1 },
                        });
                    }
                },
                else => {
                    std.debug.print("keyword attr not implemented\n", .{});
                },
            }
        },
    }
}

pub fn triggerSave(self: *Renderer, session_id: u64, message: []const u8) !void {
    const saveIndex = std.mem.bytesToValue(u32, message[0..@sizeOf(u32)]);

    for (self.stored_saves.slicedBuffer()) |*stored_save| {
        if (stored_save.active and stored_save.session_id == session_id) {
            const input = Preprocessor.copyIntoBuiltinString(message[@sizeOf(u32)..]);
            
            std.debug.print("got save index: {}, input: {s}\n", .{saveIndex, input});
        }
    }
}

pub fn renderHtml(self: *Renderer, namespace: Namespace, session: Server.Session, inner_html: html.HTML, ancestors: Ancestors, descendant: u32, var_context: *VarContext) !void {
    switch (inner_html) {
        .immediate_el => |immediate_el| {
            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = descendant,
                .item_variant = .{ .element = .{ .name = copyIntoBuiltinString(immediate_el.name.term_value.?) } },
            });

            var descendant_index: u32 = 1;

            const inner_ancestors = try incrementAncestors(descendant, ancestors);

            if (Parser.optToOpt(immediate_el.attributes)) |attributes| {
                for (attributes) |attribute| {
                    try self.renderAttribute(namespace, session, attribute, inner_ancestors, descendant_index);
                    descendant_index += 1;
                }
            }
        },
        .delayed_el => |delayed_el| {

            // var for_loop: ?html.ForExprPtr = null;

            // if (Parser.optToOpt(delayed_el.attributes)) |attributes| {
            //     for (attributes) |attribute| {
            //         switch(attribute) {
            //         }
            //     }
            // }

            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = descendant,
                .item_variant = .{ .element = .{ .name = copyIntoBuiltinString(delayed_el.B_match_open.term_value.?) } },
            });

            var descendant_index: u32 = 1;

            const inner_ancestors = try incrementAncestors(descendant, ancestors);

            if (Parser.optToOpt(delayed_el.attributes)) |attributes| {
                for (attributes) |attribute| {
                    try self.renderAttribute(namespace, session, attribute, inner_ancestors, descendant_index);
                    descendant_index += 1;
                }
            }

            for (delayed_el.children) |child| {
                try self.renderHtml(namespace, session, child, inner_ancestors, descendant_index, var_context);
                descendant_index += 1;
            }
        },
        .quoted_text => |quoted_text| {
            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = 2,
                .item_variant = .{ .text = .{ .value = copyIntoBuiltinString(quoted_text.term_value.?) } },
            });
        },
        .immediate_ref => |immediate_ref| {
            const namespaced_template = try self.preprocessor.namespacedIdentifierMatchesDeclaration(template.Template, namespace, immediate_ref.ref);

            var fresh_context = try self.evaluator.var_contexts.create();
            fresh_context.variables.reset();

            if (Parser.optToOpt(immediate_ref.args)) |args| {
                for (args.sep_items, Parser.optToOpt(namespaced_template.value.args).?.sep_items) |arg_value, template_arg| {
                    const evaluated = try self.evaluator.evalValue(namespace, arg_value, @constCast(&var_context.variables));
                    try fresh_context.appendSimple(template_arg.name.term_value.?, evaluated);
                }
            }

            const descendant_index: u32 = 1;

            try self.renderHtml(namespaced_template.namespace, session, namespaced_template.value.html, ancestors, descendant_index, fresh_context);
        },
        .delayed_ref => |delayed_ref| {
            const namespaced_template = try self.preprocessor.namespacedIdentifierMatchesDeclaration(template.Template, namespace, delayed_ref.B_match_open);

            var fresh_context = try self.evaluator.var_contexts.create();
            fresh_context.variables.reset();

            var descendant_index: u32 = 1;

            var html_vars_index: u32 = 0;

            if (Parser.optToOpt(namespaced_template.value.args)) |template_args| {
                if (Parser.optToOpt(delayed_ref.args)) |args| {
                    for (args.sep_items, template_args.sep_items[1..]) |arg_value, template_arg| {
                        const evaluated = try self.evaluator.evalValue(namespace, arg_value, @constCast(&var_context.variables));
                        try fresh_context.appendSimple(template_arg.name.term_value.?, evaluated);
                    }
                }

                try self.html_vars.append(genAncestors(&.{}));

                html_vars_index = self.html_vars.used - 1;

                try fresh_context.appendSimple(template_args.sep_items[0].name.term_value.?, .{ .html = html_vars_index });
            }

            try self.renderHtml(namespaced_template.namespace, session, namespaced_template.value.html, ancestors, descendant_index, fresh_context);

            for (delayed_ref.children) |child| {
                descendant_index += 1;
                try self.renderHtml(namespaced_template.namespace, session, child, self.html_vars.buffer[html_vars_index], descendant_index, var_context);
            }
        },
        .embedded_value => |embedded_value| {
            const evaluated = try self.evaluator.evalValue(namespace, embedded_value.value, @constCast(&var_context.variables));

            switch (evaluated) {
                .html => |inner2_html| {
                    self.html_vars.buffer[inner2_html] = ancestors;
                },
                else => {
                    const evaluated_str = try evaluated.valueToBuiltinString();

                    try self.dom_items.append(.{
                        .ancestors = ancestors,
                        .id = 2,
                        .item_variant = .{ .text = .{ .value = evaluated_str } },
                    });
                },
            }
        },
    }
}

pub fn render(self: *Renderer, session: Server.Session) ![DOMItems.as_bytes_size]u8 {
    self.evaluator.var_contexts.reset();

    const var_context = try self.evaluator.var_contexts.create();
    var_context.variables.reset();

    self.html_vars.reset();
    self.dom_items.reset();

    for (self.imported_items) |imported_item| {
        switch (imported_item.item) {
            .template => |inner_template| {
                if (std.mem.eql(u8, inner_template.name.term_value.?, "Root")) {
                    self.renderTemplate(imported_item.namespace, session, inner_template, genAncestors(&.{1}), @constCast(var_context)) catch |err| {
                        self.dom_items.reset();
                        try self.dom_items.append(.{
                            .ancestors = genAncestors(&.{1}),
                            .id = 2,
                            .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("rendering template failed: ") } },
                        });
                        try self.dom_items.append(.{
                            .ancestors = genAncestors(&.{1}),
                            .id = 3,
                            .item_variant = .{ .text = .{ .value = copyIntoBuiltinString(@errorName(err)) } },
                        });
                    };
                    break;
                }
            },
            else => {},
        }
    }

    return self.dom_items.toBytes();
}

pub fn disconnect_session(self: *Renderer, session: Server.Session) void {
    for (self.stored_saves.slicedBuffer()) |*stored_save| {
        if (stored_save.session_id == session.id) {
            stored_save.active = false;
        }
    }
}

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor, evaluator: *Evaluator, imported_items: []const Importer.ImportedItem) !*Renderer {
    const dom_items = try DOMItems.alloc(allocator);
    const stored_saves = try StoredSaves.alloc(allocator);

    for (stored_saves.buffer) |*stored_save| {
        stored_save.params = try SaveParams.alloc(allocator);
        stored_save.active = false;
    }

    const renderer = try allocator.create(Renderer);
    const html_vars = try HtmlVars.alloc(allocator);

    renderer.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .evaluator = evaluator,
        .dom_items = dom_items,
        .stored_saves = stored_saves,
        .imported_items = imported_items,
        .html_vars = html_vars,
    };

    return renderer;
}
