const std = @import("std");
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");
const Endpoint = @import("./endpoint.zig");

head_name: []const u8,
head_fields: []const []const u8,
endpoints: []const Endpoint,

const Self = @This();

const ws = shared_combinators.ws;

pub const parser = mecha.combine(.{
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char('(')),
    ws,
    mecha.ascii.alphanumeric.many(.{}).many(.{ .separator = shared_combinators.comma_surrounded_by_spaces }),
    ws,
    mecha.discard(mecha.ascii.char(')')),
    ws,
    mecha.discard(mecha.ascii.char(':')),
    mecha.discard(mecha.ascii.char('-')),
    ws,
    Endpoint.parser.many(.{ .separator = shared_combinators.comma_surrounded_by_spaces, .min = 1 }),
    ws,
    mecha.discard(mecha.ascii.char('.')),
    ws,
}).map(mecha.toStruct(Self));
