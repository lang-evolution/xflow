const std = @import("std");
const testing = std.testing;
const LOC = @import("../Location.zig").LOC;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");

pub fn MakeKeywordAttribute(keyword: V, expression_type: anytype) type {
    return LOC(struct {
        _0: Terminal(keyword),
        _1: Terminal(V.EQUALS),
        _2: Terminal(V.LEFT_BRACKET),
        bind_expr: expression_type,
        _3: Terminal(V.RIGHT_BRACKET),
    });
}

pub const KeywordAttribute = LOC(union(enum) {
    bind: MakeKeywordAttribute(V.KEYWORD_BIND, Terminal(V.IDENTIFIER)),
});

pub const BasicAttribute = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    eq_value: Optional(LOC(struct {
        _0: Terminal(V.EQUALS),
        value: Terminal(V.IDENTIFIER),
    })),
});

pub const Attribute = LOC(union(enum) {
    keyword: KeywordAttribute,
    basic: BasicAttribute,
});

pub const Attributes = LOC(union(enum) {
    continuation: LOC(struct {
        start: Attribute,
        _0: Terminal(V.COMMA),
        continued: *const Attributes,
    }),
    base: Attribute,
});

pub const ImmediatelyClosingEl = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    dot: Optional(Terminal(V.DOT)),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional(Attributes),
    _1: Terminal(V.FORWARD_SLASH),
    _2: Terminal(V.GREATER_THAN),
});

pub const Tag = LOC(union(enum) {
    template_ref: Terminal(V.TEMPLATE_REF),
    builtin: Terminal(V.IDENTIFIER),
});

pub const DelayedClosingEl = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    dot: Optional(Terminal(V.DOT)),
    name: Tag,
    attributes: Optional(Attributes),
    _1: Terminal(V.GREATER_THAN),

    children: LOC([]*const HTML),

    _2: Terminal(V.LESS_THAN),
    _3: Terminal(V.FORWARD_SLASH),
    dot2: Optional(Terminal(V.DOT)),
    name2: Tag,
    _4: Terminal(V.GREATER_THAN),
});

pub const HTML = LOC(union(enum) {
    immediately_closing: ImmediatelyClosingEl,
    delayed_closing: DelayedClosingEl,
});

test "ImmediatelyClosingEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "<input a=b />";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "DelayedClosingEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "<input a=b><div><asdf/></div></input>";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}
