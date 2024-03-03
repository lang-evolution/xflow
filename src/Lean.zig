const std = @import("std");
const testing = std.testing;
const expr = @import("./Lean/expr.zig");
const LOC = @import("./Location.zig").LOC;

// Lean field
pub const LField = LOC([]const u8);

pub fn toLField(term: anytype) LField {
    return .{
        .loc_value = term.loc_value.term_value.?,
        .location = term.location,
    };
}

pub fn flatten(alloc: std.mem.Allocator, comptime I: type, separated: anytype) std.ArrayList(I) {
    var result = std.ArrayList(I).init(alloc);
    switch (separated.loc_value) {
        .base => |base| {
            _ = result.append(base) catch unreachable;
        },
        .continuation => |continuation| {
            _ = result.append(continuation.loc_value.start) catch unreachable;
            _ = result.appendSlice(flatten(alloc, I, continuation.loc_value.continued).items) catch unreachable;
        },
    }
    return result;
}

test {
    testing.refAllDecls(@This());
}
