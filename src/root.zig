const std = @import("std");
const testing = std.testing;
pub const Parser = @import("./Parser.zig");

test {
    testing.refAllDecls(@This());
}
