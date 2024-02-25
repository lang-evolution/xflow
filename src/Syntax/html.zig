const std = @import("std");
const testing = std.testing;
const LOC = @import("../Location.zig").LOC;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const SepBy = Parser.SepBy;
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");
const template = @import("./template.zig");
const expr = @import("./expr.zig");

pub fn MakeKeywordAttribute(keyword: V, expression_type: type) type {
    return LOC(struct {
        _0: Terminal(keyword),
        _1: Terminal(V.EQUALS),
        _2: Terminal(V.LEFT_BRACKET),
        bind_expr: expression_type,
        _3: Terminal(V.RIGHT_BRACKET),
    });
}

pub const KeywordAttribute = LOC(union(enum) {
    bind_attr: MakeKeywordAttribute(V.DOT_KEYWORD_BIND, Terminal(V.IDENTIFIER)),
    delete_attr: MakeKeywordAttribute(V.DOT_KEYWORD_DELETE, expr.DeleteExpr),
    init_attr: MakeKeywordAttribute(V.DOT_KEYWORD_INIT, expr.InitExpr),
    for_attr: MakeKeywordAttribute(V.DOT_KEYWORD_FOR, expr.ForExpr),
    save_attr: MakeKeywordAttribute(V.DOT_KEYWORD_SAVE, expr.SaveExpr),
});

pub const BasicAttribute = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    eq_value: Optional(LOC(struct {
        _0: Terminal(V.EQUALS),
        value: Terminal(V.QUOTED_TEXT),
    })),
});

pub const Attribute = LOC(union(enum) {
    keyword: KeywordAttribute,
    basic: BasicAttribute,
});

pub const ImmediateEl = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional(LOC([]Attribute)),
    _1: Terminal(V.FORWARD_SLASH),
    _2: Terminal(V.GREATER_THAN),
});

pub const DelayedEl = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional(LOC([]Attribute)),
    _1: Terminal(V.GREATER_THAN),

    children: LOC([]*const HTML),

    _2: Terminal(V.LESS_THAN),
    _3: Terminal(V.FORWARD_SLASH),
    name_close: Terminal(V.IDENTIFIER),
    _4: Terminal(V.GREATER_THAN),
});

pub const RefArgs = SepBy(V.COMMA, expr.Value, struct { *const RefArgs });

pub const ImmediateRef = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    ref: Terminal(V.TEMPLATE_REF),
    _1: Terminal(V.LEFT_BRACE),
    args: Optional(RefArgs),
    _2: Terminal(V.RIGHT_BRACE),
    _3: Terminal(V.FORWARD_SLASH),
    _4: Terminal(V.GREATER_THAN),
});

pub const DelayedRef = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    ref: Terminal(V.TEMPLATE_REF),
    _1: Terminal(V.LEFT_BRACE),
    args: Optional(RefArgs),
    _2: Terminal(V.RIGHT_BRACE),
    _3: Terminal(V.GREATER_THAN),

    children: LOC([]*const HTML),

    _4: Terminal(V.LESS_THAN),
    _5: Terminal(V.FORWARD_SLASH),
    ref_close: Terminal(V.TEMPLATE_REF),
    _6: Terminal(V.GREATER_THAN),
});

pub const EmbeddedValue = LOC(struct {
    _0: Terminal(V.LEFT_BRACKET),
    value: expr.Value,
    _1: Terminal(V.RIGHT_BRACKET),
});

pub const HTML = LOC(union(enum) {
    immediate_el: ImmediateEl,
    delayed_el: DelayedEl,

    immediate_ref: ImmediateRef,
    delayed_ref: DelayedRef,

    embedded_value: EmbeddedValue,
    quoted_text: Terminal(V.QUOTED_TEXT),
});

test "ImmediateEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<input .bind=[a1] />";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "DelayedEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<input a=\"b\"><div><asdf/></div></input>";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "ImmediateRef" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<.Post(a)/>";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "DelayedRef" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<.Post(a)><div/></.Post>";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, HTML, tokens.items);

    _ = actual.success_result;

    // try pretty.print(alloc, actual, .{});
}
