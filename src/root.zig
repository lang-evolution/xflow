const std = @import("std");
const testing = std.testing;
pub const Scanner = @import("./Scanner.zig");
pub const Parser = @import("./Parser.zig");
pub const StructGen = @import("./StructGen.zig");

test {
    testing.refAllDecls(@This());
}
