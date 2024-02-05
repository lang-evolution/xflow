const std = @import("std");
const testing = std.testing;
pub const scan = @import("./scan.zig");

test {
    testing.refAllDecls(@This());
}
