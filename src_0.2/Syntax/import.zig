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

pub const AllAs = struct {
    _0: Terminal(V.STAR),
    _1: Terminal(V.KEYWORD_AS),
    variable: Terminal(V.IDENTIFIER),
};

pub const Terms = union(enum) {
    all_as: AllAs,
    destructure: Destructure,
};

pub const Import = struct {
    _0: Terminal(V.KEYWORD_IMPORT),
    path: Terminal(V.QUOTED_TEXT),
    _1: Terminal(V.KEYWORD_AS),
    name: Terminal(V.IDENTIFIER),
};
