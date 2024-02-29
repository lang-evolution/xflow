const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");

const max_diffs = 1024 * 32;
const max_attributes = 128;

xflow_file: Syntax.XFlowFile,
diffs: []LiveViewDiff,
used_diffs: usize = 0,

const Renderer = @This();

pub const ElementAttribute = struct {
    used: bool = false,
    name: []const u8 = undefined,
    value: []const u8 = undefined,
};

pub const LiveViewDiff = struct {
    parent_id: u64 = 0,
    element_name: []const u8 = undefined,
    element_attributes: []ElementAttribute,
};

fn render(self: *Renderer, template: []const u8, context: ?*Server.Context) []LiveViewDiff {
    _ = template;
    _ = context;

    return self.diffs[0..self.used_diffs];
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile) Renderer {
    const diffs = allocator.alloc(LiveViewDiff, max_diffs) catch unreachable;
    for (diffs) |*diff| {
        const element_attributes = allocator.alloc(ElementAttribute, max_attributes) catch unreachable;
        @memset(element_attributes, .{});
        diff.* = .{
            .element_attributes = element_attributes,
        };
    }
    
    return .{
        .xflow_file = xflow_file,
        .diffs = diffs,
    };
}
