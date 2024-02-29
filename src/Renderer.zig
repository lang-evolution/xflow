const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");

const max_diffs = 1024 * 32;
const max_attributes = max_diffs * 128;

xflow_file: Syntax.XFlowFile,
diffs: []LiveViewDiff,
attributes: []ElementAttribute,
used_diffs: u32 = 0,
used_attributes: u32 = 0,

const Renderer = @This();

pub const ElementAttribute = struct {
    diff: u32 = 0,
    name: [32]u8 = [_]u8{0} ** 32,
    value: [32]u8 = [_]u8{0} ** 32,
};

pub const LiveViewDiff = struct {
    parent_id: u32 = 0,
    element_name: [32]u8 = [_]u8{0} ** 32,
};

fn render(self: *Renderer, template: []const u8, context: ?*Server.Context) []LiveViewDiff {
    _ = template;
    _ = context;

    return self.diffs[0..self.used_diffs];
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile) Renderer {
    const diffs = allocator.alloc(LiveViewDiff, max_diffs) catch unreachable;
    @memset(diffs, .{});
    const attributes = allocator.alloc(ElementAttribute, max_attributes) catch unreachable;
    @memset(attributes, .{});

    std.log.info("asdf: {}", .{std.mem.sliceAsBytes(attributes[0..1]).len});

    return .{
        .xflow_file = xflow_file,
        .diffs = diffs,
        .attributes = attributes,
    };
}
