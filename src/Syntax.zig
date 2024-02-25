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

pub const HeadAttributes = LOC(union(enum) {
    continuation: LOC(struct {
        start: HeadAttribute,
        _0: Terminal(V.COMMA),
        continued: *const HeadAttributes,
    }),
    base: HeadAttribute,
});

pub const HeadClause = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: HeadAttributes,
    _1: Terminal(V.RIGHT_BRACE),
});

pub const BodyAttribute = LOC(struct {
    primary_key: Optional(Terminal(V.AT)),
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
});

pub const BodyAttributes = LOC(union(enum) {
    continuation: LOC(struct {
        start: BodyAttribute,
        _0: Terminal(V.COMMA),
        continued: *const BodyAttributes,
    }),
    base: BodyAttribute,
});

pub const BodyClause = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: BodyAttributes,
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

pub const Definition = LOC(union(enum) {
    rule: Rule,
    // template: Template,
});

pub const XFlowFile = LOC(struct {
    definitions: LOC([]const Definition),
});

test "Empty Clause Error" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "Asdf(a: b) :- B(@a: b, c: d), D().";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, Rule, tokens.items);

    var expected_tokens = std.ArrayList(V).init(alloc);
    try expected_tokens.append(V.AT);
    try expected_tokens.append(V.IDENTIFIER);

    const expected : Parser.ParseResult(Rule) = .{
        .failure_options = .{
            .expected = expected_tokens,
            .found = .{
                .variant = V.RIGHT_BRACE,
                .lexeme = null,
                .location = .{
                    .offset_start = 32,
                    .offset_end = 33,
                    .line_start = 0,
                    .line_end = 0,
                    .column_start = 32,
                    .column_end = 33,
                },
            },
        },
    };

    // try pretty.print(alloc, actual, .{});

    try testing.expectEqualDeep(expected, actual);
}

test "XFlow File" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "A(a: b) :- B(@a: b, c: d). G(a: b) :- F(@a: b, c: d).";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, XFlowFile, tokens.items);

    try pretty.print(alloc, actual, .{});
}
