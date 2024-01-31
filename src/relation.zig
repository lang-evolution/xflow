const std = @import("std");
const mecha = @import("mecha");
const parser = @import("./parser.zig");
const ClauseHead = @import("./clause_head.zig");
const ClauseEndpoint = @import("./clause_endpoint.zig");

// clause_head: ClauseHead,
// x: u8,
// endpoints: std.ArrayList(ClauseEndpoint),

head_name: []const u8,
// head_fields: [][]const u8,
head_fields: []const u8,

const Self = @This();

pub const parse = mecha.combine(.{
    mecha.ascii.alphanumeric.many(.{}),
    mecha.discard(mecha.opt(mecha.ascii.whitespace)),
    mecha.discard(mecha.ascii.char('(')),
    mecha.ascii.alphanumeric.many(.{ }),
    mecha.discard(mecha.opt(mecha.ascii.whitespace)),
    mecha.discard(mecha.ascii.char(')')),
}).map(mecha.toStruct(Self));
