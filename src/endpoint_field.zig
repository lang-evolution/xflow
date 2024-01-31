const mecha = @import("mecha");
const parser = @import("./parser.zig");
const ws = parser.ws;

// primary_key: bool,
name: []const u8,
ty: []const u8,

const Self = @This();

pub const parse = mecha.combine(.{
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char(':')),
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
}).map(mecha.toStruct(Self));
