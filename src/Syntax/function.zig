const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Reporter = @import("../Reporter.zig");
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");
const expr = @import("./expr.zig");

pub const ReturnStatement = struct {
    _0: Terminal(V.KEYWORD_RETURN),
    value: expr.Value,
    _1: Terminal(V.SEMICOLON),
};

pub const Statement = union(enum) {
    ret: ReturnStatement,
};

pub const FunctionArg = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

pub const FunctionArgs = Separated(V.COMMA, FunctionArg);

pub const Function = struct {
    _0: Terminal(V.KEYWORD_FN),
    name: Terminal(V.IDENTIFIER),
    _1: Terminal(V.LEFT_BRACE),
    args: Optional(FunctionArgs),
    _2: Terminal(V.RIGHT_BRACE),
    _3: Terminal(V.COLON),
    return_type: Terminal(V.IDENTIFIER),
    _4: Terminal(V.LEFT_CURLY_BRACE),
    statements: []const Statement,
    _5: Terminal(V.RIGHT_CURLY_BRACE),
};

