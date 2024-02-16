const std = @import("std");
const shared = @import("./shared.zig");
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const IterType = @import("./IterType.zig");
const testing = std.testing;
const Type = std.builtin.Type;

const PtrLOC = @This();

some_var: usize = 0,

pub fn handlerFn(comptime self: *PtrLOC, comptime ty: Type, possibly_recursive_reference: bool) Type {
    _ = possibly_recursive_reference;
    comptime {
        @compileLog(self.some_var);
        // return @typeInfo(ty);
        return ty;
    }
}

pub fn apply(comptime T: type) type {
    return @Type(IterType.iterType(T, PtrLOC, @constCast(&PtrLOC{})));
}
