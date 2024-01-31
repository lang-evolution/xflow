const std = @import("std");
const testing = std.testing;
pub const parser = @import("./parser.zig");

test {
    testing.refAllDecls(@This());
}
