const std = @import("std");
const mecha = @import("mecha");
const parser = @import("./parser.zig");

// clause_head: ClauseHead,
// x: u8,
// endpoints: std.ArrayList(ClauseEndpoint),

head_name: []const u8,
head_fields: [][]const u8,

endpoints: [][]const u8,

const Self = @This();

const ws = parser.ws;

pub const parse = mecha.combine(.{
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char('(')),
    ws,
    mecha.ascii.alphanumeric.many(.{}).many(.{ .separator = parser.comma_surrounded_by_spaces }),
    ws,
    mecha.discard(mecha.ascii.char(')')),
    ws,
    mecha.discard(mecha.ascii.char(':')),
    mecha.discard(mecha.ascii.char('-')),
    ws,
    mecha.ascii.alphanumeric.many(.{}).many(.{ .separator = parser.comma_surrounded_by_spaces }),
    ws,
}).map(mecha.toStruct(Self));
