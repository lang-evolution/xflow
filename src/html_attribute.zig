const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");

name: []const u8,
value: []const u8,

const Self = @This();

const ws = shared_combinators.ws;

pub const parser = mecha.combine(.{
    ws,
    shared_combinators.tag_or_attribute,
    ws,
    mecha.discard(mecha.ascii.char('=')),
    ws,
    mecha.oneOf(.{
        mecha.combine(.{
            mecha.discard(mecha.ascii.char('"')),
            mecha.ascii.not(mecha.ascii.whitespace).many(.{}),
            mecha.discard(mecha.ascii.char('"')),
        }),
        mecha.combine(.{
            mecha.discard(mecha.ascii.char('\'')),
            mecha.ascii.not(mecha.ascii.whitespace).many(.{}),
            mecha.discard(mecha.ascii.char('\'')),
        }),
    }),
    ws,
}).map(mecha.toStruct(Self));
