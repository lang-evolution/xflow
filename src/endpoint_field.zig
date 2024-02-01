const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");
const ws = shared_combinators.ws;

primary_key: bool,
name: []const u8,
ty: []const u8,

const Self = @This();

fn toBool(val: ?u8) bool {
    return val != null;
}

pub const parser = mecha.combine(.{
    ws,
    mecha.opt(mecha.ascii.char('@')).map(toBool),
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char(':')),
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
}).map(mecha.toStruct(Self));
