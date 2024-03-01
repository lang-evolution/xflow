const std = @import("std");
const Renderer = @import("./Renderer.zig");
const payload = @import("./payload.zig");

// 128 Megabytes
const memory_size = 1024 * 1024 * 128;

// var alloc_buffer: [memory_size]u8 = undefined;
// var fba = std.heap.FixedBufferAllocator.init(&alloc_buffer);
// const allocator = fba.allocator();

pub fn main() !void {}

// the size of the render data is included in a header 
var render_buffer: [Renderer.payload_buffer_size]u8 = undefined;

var output_buffer: [memory_size]u8 = undefined;
var output_size: usize = 0; 

export fn renderBufferStart() usize {
    return @intFromPtr(&render_buffer[0]);
}

export fn outputBufferStart() usize {
    return @intFromPtr(&output_buffer[0]);
}

export fn outputBufferSize() usize {
    return output_size;
}

export fn render() void {
    const render_payload = payload.deserialize(Renderer.RenderPayload, &render_buffer);

    const output_msg = "hello from zig wasm";
    std.mem.copyForwards(u8, &output_buffer, output_msg);
    output_size = output_msg.len;
    
    std.log.info("got: {}", .{render_payload.diffs.buffer[0].parent_id});
}
