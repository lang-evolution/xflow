const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Server = @import("./Server.zig");

const max_diffs = 1024 * 32;
const max_attributes = max_diffs * 128;
const payload_buffer_size = @sizeOf(PayloadHeader) + @sizeOf(LiveViewDiff) * max_diffs + @sizeOf(ElementAttribute) * max_attributes;

pub const DiffData = struct {
    diffs: []align(1) LiveViewDiff,
    attributes: []align(1) ElementAttribute,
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
    std.mem.copyForwards(u8, payload_buffer[0..], &header_bytes);

    const diff_bytes = std.mem.sliceAsBytes(diff_data.diffs[0..diff_data.used_diffs]);
    std.mem.copyForwards(u8, payload_buffer[header_bytes.len..], diff_bytes);

    const attribute_bytes = std.mem.sliceAsBytes(diff_data.attributes[0..diff_data.used_attributes]);
    std.mem.copyForwards(u8, payload_buffer[header_bytes.len + diff_bytes.len ..], attribute_bytes);

    return payload_buffer[0 .. header_bytes.len + diff_bytes.len + attribute_bytes.len];
}

pub fn diffs_from_payload(payload: []u8) DiffData {
    const payload_header: *align(1) PayloadHeader = std.mem.bytesAsValue(PayloadHeader, &payload[0]);
    const payload_diffs = payload[@sizeOf(PayloadHeader) .. @sizeOf(PayloadHeader) + payload_header.used_diffs * @sizeOf(LiveViewDiff)];
    const diffs = std.mem.bytesAsSlice(LiveViewDiff, payload_diffs);
    const payload_attributes = payload[@sizeOf(PayloadHeader) + payload_header.used_diffs * @sizeOf(LiveViewDiff) ..];
    const attributes = std.mem.bytesAsSlice(ElementAttribute, payload_attributes);
    return DiffData{
        .diffs = diffs,
        .attributes = attributes,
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

    const diffs = alloc.alloc(LiveViewDiff, max_diffs) catch unreachable;
    @memset(diffs, .{});
    const attributes = alloc.alloc(ElementAttribute, max_attributes) catch unreachable;
    @memset(attributes, .{});

    std.mem.copyForwards(u8, &diffs[0].element_name, "asdf");
    std.mem.copyForwards(u8, &attributes[3].name, "attr0");

    const diff_data = .{
        .diffs = diffs,
        .attributes = attributes,
        .used_diffs = 2,
        .used_attributes = 4,
    };

    const payload_buffer = alloc.alloc(u8, payload_buffer_size) catch unreachable;
    const payload = diffs_to_payload(diff_data, payload_buffer);
    const deserialized_diff_data = diffs_from_payload(payload);

    // std.debug.print("got: {s}", .{deserialized_diff_data.attributes[3].name});
    // try testing.expectEqualStrings(&deserialized_diff_data.attributes[3].name, "attr0");

    try testing.expectEqual(deserialized_diff_data.used_diffs, 2);
    try testing.expectEqual(deserialized_diff_data.used_attributes, 4);
}
