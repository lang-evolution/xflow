const std = @import("std");
const Reporter = @import("./Reporter.zig");
const Evaluator = @import("./Evaluator.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Server = @import("./Server.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;

const max_elements = 512;
const max_ancestor_depth = 16;

const Renderer = @This();
pub const DOMItems = DoubleSlice(DOMItem, max_elements);

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,

dom_items: DOMItems,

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

pub fn render(self: *Renderer, session: Server.Session) ![DOMItems.as_bytes_size]u8 {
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

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor, evaluator: *Evaluator) !*Renderer {
    const dom_items = try DOMItems.alloc(allocator);
    const renderer = try allocator.create(Renderer);

    renderer.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .evaluator = evaluator,
        .dom_items = dom_items,
    };

    return renderer;
}
