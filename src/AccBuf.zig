const std = @import("std");
const FixedBufferStream = std.io.FixedBufferStream;
const Slice = std.io.fixed_buffer_stream.Slice;

const buffer_size = 4096;
const AccBuf = @This();

buffer: [buffer_size]u8,
fixed_buffer_stream: FixedBufferStream([]u8),

pub fn write(self: *AccBuf, add: []const u8) !void {
   _ = try self.fixed_buffer_stream.writer().write(add); 
}

pub fn print(self: *AccBuf, comptime format: []const u8, args: anytype) !void {
    _ = try self.fixed_buffer_stream.writer().print(format, args);
}

pub fn getWritten(self: *AccBuf) []const u8 {
    return self.fixed_buffer_stream.getWritten();
}

pub fn init() AccBuf {
    var buffer: [buffer_size]u8 = undefined;
    
    return .{
        .buffer = buffer,
        .fixed_buffer_stream = std.io.fixedBufferStream(&buffer),
    };
}
