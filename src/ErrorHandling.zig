const Location = @import("./Location.zig");

pub const Err = struct {
    message: []const u8,
    location: Location,
};

pub fn Result(comptime T: type) type {
    return union(enum) {
        success: T,
        err: Err,
    };
}
