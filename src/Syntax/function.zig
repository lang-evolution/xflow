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

pub const VarInitStatement = struct {
    _0: Terminal(V.KEYWORD_VAR),
    name: Terminal(V.IDENTIFIER),
    _1: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),

    _2: Terminal(V.EQUALS),
    value: expr.Value,

    _3: Terminal(V.SEMICOLON),
};

pub const VarAssignStatement = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.EQUALS),
    value: expr.Value,
    _1: Terminal(V.SEMICOLON),
};

pub const ReturnStatement = struct {
    _0: Terminal(V.KEYWORD_RETURN),
    value: Optional(expr.Value),
    _1: Terminal(V.SEMICOLON),
};

pub const IfBody = struct {
    _1: Terminal(V.LEFT_BRACE),
    value: expr.Value,
    _2: Terminal(V.RIGHT_BRACE),
    _3: Terminal(V.LEFT_CURLY_BRACE),
    inner_statements: []const Statement,
    _4: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const ElseIfStatement = struct {
    _0: Terminal(V.KEYWORD_ELSE),
    _1: Terminal(V.KEYWORD_IF),
    body: IfBody,
};

pub const ElseStatement = struct {
    _0: Terminal(V.KEYWORD_ELSE),
    _1: Terminal(V.LEFT_CURLY_BRACE),
    inner_statements: []const Statement,
    _2: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const IfStatement = struct {
    _0: Terminal(V.KEYWORD_IF),
    body: IfBody,
    if_else_statements: []ElseIfStatement,
    else_statement: Optional(ElseStatement),
};

pub const ValueStatement = struct {
    value: expr.Value,
    _0: Terminal(V.SEMICOLON),
};

pub const Statement = union(enum) {
    if_statement: IfStatement,
    return_statement: ReturnStatement,
    var_init_statement: VarInitStatement,
    value_statement: ValueStatement,
    var_assign_statement: VarAssignStatement,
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
    return_type: Terminal(V.IDENTIFIER),
    _4: Terminal(V.LEFT_CURLY_BRACE),
    statements: []const Statement,
    _5: Terminal(V.RIGHT_CURLY_BRACE),
};
