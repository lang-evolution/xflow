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

pub const DOMAttribute = struct {
    key: BuiltinString,
    value: BuiltinString,
};

pub const DOMText = struct {
    value: BuiltinString,
};

pub const DOMItemVariant = union(enum) {
    element: DOMElement,
    attribute: DOMAttribute,
    text: DOMText,
};

pub const DOMItem = struct {
    ancestors: [max_ancestor_depth]usize,
    item_variant: DOMItemVariant,
};

pub fn genAncestors(outer_ancestors: []const usize) [max_ancestor_depth] usize {
    var ancestors: [max_ancestor_depth]usize = undefined;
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
        .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("hello") } },
    });

    try self.dom_items.append(.{
        .ancestors = genAncestors(&.{1}),
        .item_variant = .{ .text = .{ .value = copyIntoBuiltinString("hello") } },
    });
    
    // const result: [DOMItems.as_bytes_size]u8 = undefined;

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
