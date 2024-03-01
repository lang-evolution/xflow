const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");
const payload = @import("./payload.zig");

const max_diffs = 1024 * 32;
const max_attributes = max_diffs * 128;
const payload_buffer_size = @sizeOf(payload.PayloadHeader(RenderPayload)) + @sizeOf(LiveViewDiff) * max_diffs +
    @sizeOf(ElementAttribute) * max_attributes;

pub const RenderPayload = struct {
    diffs: struct {
        buffer: []align(1) LiveViewDiff,
        used_items: u32,
    },
    attributes: struct {
        buffer: []align(1) ElementAttribute,
        used_items: u32,
    },
};

xflow_file: Syntax.XFlowFile,

payload_buffer: []u8,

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

    const payload_buffer = allocator.alloc(u8, payload_buffer_size) catch unreachable;

    std.log.info("asdf: {}", .{std.mem.asBytes(attributes[0..1]).len});

    return .{
        .xflow_file = xflow_file,
        .diff_data = .{
            .diffs = diffs,
            .attributes = attributes,
        },
        .payload_buffer = payload_buffer,
    };
}

test "RenderPayload to bytes and back" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const diffs = alloc.alloc(LiveViewDiff, max_diffs) catch unreachable;
    @memset(diffs, .{});
    const attributes = alloc.alloc(ElementAttribute, max_attributes) catch unreachable;
    @memset(attributes, .{});

    diffs[0].parent_id = 399;
    attributes[3].diff = 28;

    const render_payload = .{
        .diffs = .{
            .buffer = diffs,
            .used_items = 2,
        },
        .attributes = .{
            .buffer = attributes,
            .used_items = 4,
        },
    };

    const payload_buffer = alloc.alloc(u8, payload_buffer_size) catch unreachable;
    const bytes = payload.serialize(RenderPayload, render_payload, payload_buffer);
    const deserialized_payload = payload.deserialize(RenderPayload, bytes);

    try testing.expectEqual(deserialized_payload.diffs.used_items, 2);
    try testing.expectEqual(deserialized_payload.attributes.used_items, 4);

    try testing.expectEqual(deserialized_payload.diffs.buffer[0].parent_id, 399);
    try testing.expectEqual(deserialized_payload.attributes.buffer[3].diff, 28);
}
