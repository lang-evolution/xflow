const std = @import("std");
const AccBuf = @This();

const buffer_size = 4096;

buffer: [buffer_size]u8,
used: usize,

pub fn write(self: *AccBuf, add: []const u8) !void {
    if (add.len + self.used >= buffer_size) return error.AccBufferOverflow;

    for (0..add.len) |index| {
        self.buffer[self.used + index] = add[index];
    }

    self.used += add.len;
}

pub fn getWritten(self: *AccBuf) []const u8 {
    return self.buffer[0..self.used];
}

pub fn init() AccBuf {
    return .{
        .used = 0,
        .buffer = undefined,
    };
}
