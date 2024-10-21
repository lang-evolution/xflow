const std = @import("std");
const Reporter = @import("./Reporter.zig");
const Evaluator = @import("./Evaluator.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Server = @import("./Server.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const html = @import("./Syntax/html.zig");
const template = @import("./Syntax/template.zig");
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;

const max_elements = 512;
const max_ancestor_depth = 16;
const max_variables = 1024;

const Renderer = @This();
pub const DOMItems = DoubleSlice(DOMItem, max_elements);
pub const Variables = DoubleSlice(Variable, max_variables);

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,
imported_items: []const Importer.ImportedItem,
variables: Variables,
dom_items: DOMItems,

pub const Variable = struct {
    value: Preprocessor.BuiltinValue,
    ancestors: Ancestors,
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

pub const DOMItemVariant = union(enum) {
    element: DOMElement,
    prop_or_attribute: DOMPropOrAttribute,
    text: DOMText,
};

pub const Ancestors = [max_ancestor_depth]u32;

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

pub fn render1(self: *Renderer, session: Server.Session) ![DOMItems.as_bytes_size]u8 {
    _ = session;

    self.dom_items.reset();

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{1}),
        .id = 2,
        .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("hello ") } },
    });

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{1}),
        .id = 3,
        .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("world333") } },
    });

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{1}),
        .id = 4,
        .item_variant = .{ .element = .{ .name = copyIntoBuiltinString("div") } },
    });

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{ 1, 4 }),
        .id = 5,
        .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("descendant") } },
    });

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{ 1, 4 }),
        .id = 6,
        .item_variant = .{
            .prop_or_attribute = .{
                .key = copyIntoBuiltinString("style"),
                .value = copyIntoBuiltinString("background: pink"),
                .prop_or_attribute = .Attribute,
            },
        },
    });

    return self.dom_items.toBytes();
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

pub fn renderTemplate(self: *Renderer, session: Server.Session, inner_template: template.Template, ancestors: Ancestors) !void {
    try self.renderHtml(session, inner_template.html, ancestors, 2);
}

pub fn renderHtml(self: *Renderer, session: Server.Session, inner_html: html.HTML, ancestors: Ancestors, descendant: u32) !void {

    // for (inner_template.args) |arg| {
    //  TODO
    // }

    switch (inner_html) {
        .delayed_el => |delayed_el| {
            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = descendant,
                .item_variant = .{ .element = .{ .name = copyIntoBuiltinString(delayed_el.B_match_open.term_value.?) } },
            });
            
            const inner_ancestors = try incrementAncestors(descendant, ancestors);

            for (delayed_el.children, 0..) |child, index| {
                try self.renderHtml(session, child, inner_ancestors, @truncate(index));
            }
        },
        .quoted_text => |quoted_text| {
            try self.dom_items.append(.{
                .ancestors = ancestors,
                .id = 2,
                .item_variant = .{ .text = .{ .value = copyIntoBuiltinString(quoted_text.term_value.?) } },
            });
        },
        else => {},
    }
}

pub fn render(self: *Renderer, session: Server.Session) ![DOMItems.as_bytes_size]u8 {
    // find the home element

    self.variables.reset();

    for (self.imported_items) |imported_item| {
        switch (imported_item.item) {
            .template => |inner_template| {
                if (std.mem.eql(u8, inner_template.name.term_value.?, "Root")) {
                    self.renderTemplate(session, inner_template, genAncestors(&.{1})) catch |err| {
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

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor, evaluator: *Evaluator, imported_items: []const Importer.ImportedItem) !*Renderer {
    const dom_items = try DOMItems.alloc(allocator);
    const variables = try Variables.alloc(allocator);
    const renderer = try allocator.create(Renderer);

    renderer.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .evaluator = evaluator,
        .dom_items = dom_items,
        .imported_items = imported_items,
        .variables = variables,
    };

    return renderer;
}
