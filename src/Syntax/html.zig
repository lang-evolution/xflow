const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Token = @import("../Token.zig");
const Reporter = @import("../Reporter.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");
const template = @import("./template.zig");
const expr = @import("./expr.zig");
const Namespace = @import("../Preprocessor.zig").Namespace;

pub fn MakeKeywordAttribute(keyword: V, expression_type: type) type {
    return struct {
        _0: Terminal(keyword),
        _1: Terminal(V.EQUALS),
        _2: Terminal(V.LEFT_BRACKET),
        bind_expr: expression_type,
        _3: Terminal(V.RIGHT_BRACKET),
    };
}

pub const KeywordAttribute = union(enum) {
    // bind_attr: MakeKeywordAttribute(V.DOT_KEYWORD_BIND, expr.BindExpr),
    // delete_attr: MakeKeywordAttribute(V.DOT_KEYWORD_DELETE, expr.DeleteExpr),
    // init_attr: MakeKeywordAttribute(V.DOT_KEYWORD_INIT, expr.InitExpr),
    for_attr: MakeKeywordAttribute(V.DOT_KEYWORD_FOR, expr.ForExpr),
    save_attr: MakeKeywordAttribute(V.DOT_KEYWORD_SAVE, expr.SaveExpr),
};

pub const BasicAttributeEquals = union(enum) {
    text: Terminal(V.QUOTED_TEXT),
    value: EmbeddedValue,
};

pub const BasicAttribute = struct {
    name: Terminal(V.IDENTIFIER),
    eq_value: Optional(struct {
        _0: Terminal(V.EQUALS),
        value: BasicAttributeEquals,
    }),
};

pub const Attribute = union(enum) {
    keyword: KeywordAttribute,
    basic: BasicAttribute,
};

pub const ImmediateEl = struct {
    _0: Terminal(V.LESS_THAN),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional([]Attribute),
    _1: Terminal(V.FORWARD_SLASH),
    _2: Terminal(V.GREATER_THAN),
};

pub const DelayedEl = struct {
    _0: Terminal(V.LESS_THAN),
    B_match_open: Terminal(V.IDENTIFIER),
    attributes: Optional([]Attribute),
    _1: Terminal(V.GREATER_THAN),

    children: []HTML,

    _2: Terminal(V.LESS_THAN),
    _3: Terminal(V.FORWARD_SLASH),
    B_match_close: Terminal(V.IDENTIFIER),
    _4: Terminal(V.GREATER_THAN),
};

pub const RefArgs = Separated(V.COMMA, expr.Value);

pub const ImmediateRef = struct {
    _0: Terminal(V.LESS_THAN),
    _1: Terminal(V.DOT),
    ref: expr.NamespacedIdentifier,
    _2: Terminal(V.LEFT_BRACE),
    args: Optional(RefArgs),
    _3: Terminal(V.RIGHT_BRACE),
    _4: Terminal(V.FORWARD_SLASH),
    _5: Terminal(V.GREATER_THAN),
};

pub const DelayedRef = struct {
    _0: Terminal(V.LESS_THAN),
    _1: Terminal(V.DOT),
    B_match_open: expr.NamespacedIdentifier,
    _2: Terminal(V.LEFT_BRACE),
    args: Optional(RefArgs),
    _3: Terminal(V.RIGHT_BRACE),
    _4: Terminal(V.GREATER_THAN),

    children: []HTML,

    _5: Terminal(V.LESS_THAN),
    _6: Terminal(V.FORWARD_SLASH),
    _7: Terminal(V.DOT),
    B_match_close: expr.NamespacedIdentifier,
    _8: Terminal(V.GREATER_THAN),
};

pub const EmbeddedValue = struct {
    _0: Terminal(V.LEFT_BRACKET),
    value: expr.Value,
    _1: Terminal(V.RIGHT_BRACKET),
};

pub const HTML = union(enum) {
    immediate_el: ImmediateEl,
    delayed_el: DelayedEl,

    immediate_ref: ImmediateRef,
    delayed_ref: DelayedRef,

    embedded_value: EmbeddedValue,
    quoted_text: Terminal(V.QUOTED_TEXT),
};

test "ImmediateEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<input .bind=[a1] />";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, HTML, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "DelayedEl" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<input a=\"b\"><div><asdf/></div></input>";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, HTML, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "ImmediateRef" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<.Post(a)/>";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, HTML, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "DelayedRef" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "<.Post(a)><div/></.Post>";
    const namespace = Namespace.srcOnly(rule_src);
    const reporter = try Reporter.init(alloc);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, HTML, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}
