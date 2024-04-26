const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Between = Parser.Between;
const Reporter = @import("../Reporter.zig");
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");
const rule = @import("./rule.zig");
const expr = @import("./expr.zig");

pub const Attributes = Separated(V.COMMA, expr.Value);

pub const New = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: Attributes,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const Previous = struct {
    name: Terminal(V.IDENTIFIER),
    _1: Terminal(V.LEFT_BRACE),
    attributes: Attributes,
    _2: Terminal(V.RIGHT_BRACE),
    _3: Terminal(V.DOT),
};

pub const Migration = struct {
    new: New,
    _0: Terminal(V.EQUALS),
    previous: Previous,
};

pub const Migrations = struct {
    _0: Terminal(V.KEYWORD_MIGRATE),
    _1: Terminal(V.LEFT_CURLY_BRACE),
    migrations: []const Migration,
    _2: Terminal(V.RIGHT_CURLY_BRACE),
};
