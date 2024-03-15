const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Token = @import("../Token.zig");
const V = Token.Variant;

pub const Import = struct {
    _0: Terminal(V.KEYWORD_IMPORT),
    variable: Terminal(V.IDENTIFIER),
    _1: Terminal(V.KEYWORD_FROM),
    path: Terminal(V.QUOTED_TEXT),
};
