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
const function = @import("./function.zig");
const Statement = function.Statement;

pub const FnTest = struct {
    _0: Terminal(V.KEYWORD_FN_TEST),
    name: Terminal(V.QUOTED_TEXT),
    _1: Terminal(V.LEFT_CURLY_BRACE),
    statements: []const Statement,
    _2: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const Test = union(enum) {
    fn_test: FnTest,
    // query_test: QueryTest,
};
