const std = @import("std");

// 128 Megabytes
const memory_size = 1024 * 1024 * 128;

var buffer: [memory_size]u8 = undefined;

pub fn main() !void {
    var fba = std.heap.FixedBufferAllocator.init(&buffer);
    const allocator = fba.allocator();

    const memory = try allocator.alloc(u8, 100);
    defer allocator.free(memory);

    std.debug.print("asdf {any}\n", .{memory});
}

export fn recieveMessage(x: usize) void {
    std.debug.print("got: {}\n", .{x});
}
