const std = @import("std");
const Renderer = @import("./Renderer.zig");
const payload = @import("./payload.zig");

// // 128 Megabytes
// const memory_size = 1024 * 1024 * 128;

// var alloc_buffer: [memory_size]u8 = undefined;
// var fba = std.heap.FixedBufferAllocator.init(&alloc_buffer);
// const allocator = fba.allocator();

pub fn main() !void {}

var render_buffer: [Renderer.payload_buffer_size]u8 = undefined;

export fn renderBufferStart() usize {
    return @intFromPtr(&render_buffer[0]);
}

export fn render() void {
    const render_payload = payload.deserialize(Renderer.RenderPayload, &render_buffer);
    std.log.info("got: {}", .{render_payload.diffs.buffer[0].parent_id});
}
