const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Token = @import("../Token.zig");
const V = Token.Variant;

pub const DestructureVals = Separated(V.COMMA, Terminal(V.IDENTIFIER));

pub const Destructure = struct {
    _0: Terminal(V.LEFT_CURLY_BRACE),
    vals: DestructureVals,
    _1: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const Terms = union(enum) {
    variable: Terminal(V.IDENTIFIER),
    destructure: Destructure,
};

pub const Import = struct {
    _0: Terminal(V.KEYWORD_IMPORT),
    terms: Terms,
    _1: Terminal(V.KEYWORD_FROM),
    path: Terminal(V.QUOTED_TEXT),
};
