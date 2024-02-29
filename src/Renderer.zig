const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");

const max_diffs = 1024 * 32;
const max_attributes = max_diffs * 128;
const payload_buffer_size = @sizeOf(PayloadHeader) + @sizeOf(LiveViewDiff) * max_diffs + @sizeOf(ElementAttribute) * max_attributes;

pub const DiffData = struct {
    diffs: []LiveViewDiff,
    attributes: []ElementAttribute,
    used_diffs: u32 = 0,
    used_attributes: u32 = 0,
};

xflow_file: Syntax.XFlowFile,
diff_data: DiffData,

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

pub const PayloadHeader = struct {
    used_diffs: u32,
    used_attributes: u32,
};

pub fn diffs_to_payload(diff_data: DiffData, payload_buffer: []u8) []u8 {
    const header_bytes = std.mem.toBytes(PayloadHeader{
        .used_diffs = diff_data.used_diffs,
        .used_attributes = diff_data.used_attributes,
    });
    std.mem.copyBackwards(u8, payload_buffer[0..], &header_bytes);

    // const diff_bytes = std.mem.sliceAsBytes(diff_data.diffs);
    // std.mem.copyBackwards(u8, &payload_buffer[@sizeOf(PayloadHeader)], diff_bytes);

    // _ = diff_data;

    return payload_buffer[0..@sizeOf(PayloadHeader)];
}

pub fn diffs_from_payload(payload: []u8) DiffData {
    const payload_header: *align(1) PayloadHeader = std.mem.bytesAsValue(PayloadHeader, &payload[0]);
    return DiffData{
        .diffs = undefined,
        .attributes = undefined,
        .used_diffs = payload_header.used_diffs,
        .used_attributes = payload_header.used_attributes,
    };
}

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

test "Diffs to payload and back" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const diff_data = .{
        .diffs = undefined,
        .attributes = undefined,
        .used_diffs = 33,
        .used_attributes = 44,
    };

    const payload_buffer = alloc.alloc(u8, payload_buffer_size) catch unreachable;
    const payload = diffs_to_payload(diff_data, payload_buffer);
    const deserialized_diff_data = diffs_from_payload(payload);

    try testing.expectEqual(deserialized_diff_data.used_diffs, 33);
    try testing.expectEqual(deserialized_diff_data.used_attributes, 44);
}
