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

pub const Attribute = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    eq_value: Optional(LOC(struct {
        _0: Terminal(V.EQUALS),
        // TODO replace this with expression
        value: Terminal(V.IDENTIFIER),
    })),
});

pub const Attributes = LOC(union(enum) {
    continuation: LOC(struct {
        start: Attribute,
        _0: Terminal(V.COMMA),
        continued: *const Attributes,
    }),
    base: Attribute,
});

pub const ImmediatelyClosingTag = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    dot: Optional(Terminal(V.DOT)),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional(Attributes),
    _1: Terminal(V.FORWARD_SLASH),
    _2: Terminal(V.GREATER_THAN),
});

pub const DelayedClosingTag = LOC(struct {
    _0: Terminal(V.LESS_THAN),
    dot: Optional(Terminal(V.DOT)),
    name: Terminal(V.IDENTIFIER),
    attributes: Optional(Attributes),
    _1: Terminal(V.GREATER_THAN),

    children: LOC([]*const HTML),
    
    _2: Terminal(V.LESS_THAN),
    _3: Terminal(V.FORWARD_SLASH),
    dot2: Optional(Terminal(V.DOT)),
    name2: Terminal(V.IDENTIFIER),
    _4: Terminal(V.GREATER_THAN),
});

pub const HTML = LOC(union(enum) {
    immediately_closing: ImmediatelyClosingTag,
    delayed_closing: DelayedClosingTag,
});

test "ImmediatelyClosingTag" {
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

test "DelayedClosingTag" {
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
