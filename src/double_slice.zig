const std = @import("std");

/// A double slice is a slice within a slice
/// its purpose is to allow for static allocation
/// at startup
pub fn DoubleSlice(comptime T: type, inner_max_used: usize) type {
    return struct {
        buffer: []align(1) T,
        used: u32 = 0,

        pub const max_used = inner_max_used;
        pub const size = @sizeOf(T) * inner_max_used;

        pub fn alloc(allocator: std.mem.Allocator) !@This() {
            return .{
                .buffer = try allocator.alloc(T, max_used),
                .used = 0,
            };
        }

        pub fn sliced_buffer(self: *@This()) []align(1) T {
            return self.buffer[0..self.used];
        }

        pub fn reset(self: *@This()) void {
            self.used = 0;
        }

        pub fn use_multiple(self: *@This(), count: u32) ![]align(1) T {
            if (self.used + count >= max_used) {
                std.debug.print("DoubleSlice of '{s}' is over its memory limit of {} items\n", .{@typeName(T), max_used});
                return error.DoubleSliceOutOfMemory;
            } else {
                const slice = self.buffer[self.used..self.used + count];
                self.used += count;
                return slice;
            }
        }

        pub fn append(self: *@This(), item: T) !void {
            if (self.used == max_used) {
                std.debug.print("DoubleSlice of '{s}' is over its memory limit of {} items\n", .{@typeName(T), max_used});
                return error.DoubleSliceOutOfMemory;
            } else {
                self.buffer[self.used] = item;
                self.used += 1;
            }
        }

        pub fn create(self: *@This()) !*align(1) T {
            if (self.used == max_used) {
                std.debug.print("DoubleSlice of '{s}' is over its memory limit of {} items\n", .{@typeName(T), max_used});
                return error.DoubleSliceOutOfMemory;
            } else {
                // switch(@typeInfo(T)) {
                //     .Struct => {
                //         self.buffer[self.used] = .{};
                //     },
                //     else => {},
                // }
                const current_used = self.used;
                self.used += 1;
                return @constCast(&self.buffer[current_used]);
            }
        }
    };
}
