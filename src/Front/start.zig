const std = @import("std");

// 128 Megabytes
const memory_size = 1024 * 1024 * 128;

var alloc_buffer: [memory_size]u8 = undefined;

pub fn main() !void {
    var fba = std.heap.FixedBufferAllocator.init(&alloc_buffer);
    const allocator = fba.allocator();

    const memory = try allocator.alloc(u8, 100);
    defer allocator.free(memory);

    // std.debug.print("asdf {any}\n", .{memory});
}

export fn bufferStart() usize {
    return @intFromPtr(&alloc_buffer[0]);
}

export fn printStart() void {
    std.debug.print("first item: {}\n", .{alloc_buffer[0]});
}

export fn recieveMessage(buff: [*]u8, size: usize) void {
    std.debug.print("offset: {}\n", .{@intFromPtr(&alloc_buffer[0])});
    for (0..size) |buff_index| {
        std.debug.print("got: {} - {}\n", .{ buff_index, buff[buff_index] });
    }
}
