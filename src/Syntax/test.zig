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
const function = @import("./function.zig");
const Statement = function.Statement;

pub const FnTest = struct {
    _0: Terminal(V.KEYWORD_FN_TEST),
    name: Terminal(V.QUOTED_TEXT),
    _1: Terminal(V.LEFT_CURLY_BRACE),
    statements: []const Statement,
    _2: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const QueryTestClause = struct {
    namespaced_ident: expr.NamespacedIdentifier,
    _0: Terminal(V.LEFT_BRACE),
    literal_values: expr.LiteralValues,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const QueryTestClauses = Separated(V.COMMA, QueryTestClause);

pub const QueryTest = struct {
    _0: Terminal(V.KEYWORD_QUERY_TEST),
    name: Terminal(V.QUOTED_TEXT),
    _1: Terminal(V.LEFT_CURLY_BRACE),

    _2: Terminal(V.KEYWORD_INPUTS),
    _3: Terminal(V.LEFT_CURLY_BRACE),
    input_clauses: QueryTestClauses,
    _4: Terminal(V.RIGHT_CURLY_BRACE),

    _5: Terminal(V.KEYWORD_EXPECTED_OUTPUTS),
    _6: Terminal(V.LEFT_CURLY_BRACE),
    expected_output_rule_heads: QueryTestClauses,
    _7: Terminal(V.RIGHT_CURLY_BRACE),

    _8: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const Test = union(enum) {
    fn_test: FnTest,
    query_test: QueryTest,
};
