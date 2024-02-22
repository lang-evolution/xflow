const std = @import("std");
const testing = std.testing;
const LOC = @import("./Location.zig").LOC;
const Parser = @import("./Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Scanner = @import("./Scanner.zig");

pub const HeadAttribute = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
});

pub const HeadClause = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: LOC([]const HeadAttribute),
    _1: Terminal(V.RIGHT_BRACE),
});

pub const BodyAttribute = LOC(struct {
    primary_key: Optional(Terminal(V.AT)),
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
});

pub const BodyClause = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: LOC([]const BodyAttribute),
    _1: Terminal(V.RIGHT_BRACE),
});

pub const Body = LOC(union(enum) {
    continuation: LOC(struct {
        start: BodyClause,
        _0: Terminal(V.COMMA),
        continued: *const Body,
    }),
    base: BodyClause,
});

pub const Rule = LOC(struct {
    head: HeadClause,
    _0: Terminal(V.CLAUSE_IMPLIES),
    body: Body,
    _1: Terminal(V.DOT),
});

test "Empty Rule" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "Asdf() :- B().";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const parsed = Parser.parseLeaky(alloc, Rule, tokens.items);

    try pretty.print(alloc, parsed, .{});
}
