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

pub const HeadAttributes = Separated(V.COMMA, Terminal(V.IDENTIFIER));

pub const HeadClause = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: HeadAttributes,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const BodyAttribute = struct {
    primary_key: Optional(Terminal(V.AT)),
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

pub const BodyAttributes = Separated(V.COMMA, BodyAttribute);

pub const BodyClause = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: BodyAttributes,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const Body = Separated(V.COMMA, BodyClause);

pub const Rule = struct {
    head: HeadClause,
    _0: Terminal(V.CLAUSE_IMPLIES),
    body: Body,
    _1: Terminal(V.DOT),
};

test "Empty Clause Error" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "Asdf(a) :- B(@a: b, c: d), D().";
    const reporter = try Reporter.init(alloc, rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter)).tokens;
    const actual = Parser.parseLeaky(alloc, Rule, tokens.items, reporter);

    // try pretty.print(alloc, actual, .{});

    try testing.expectEqual(error.ParserFailed, actual);
}
