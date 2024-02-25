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
const html = @import("./html.zig");
const HTML = html.HTML;

pub const TemplateArg = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
});

pub const TemplateArgs = LOC(union(enum) {
    continuation: LOC(struct {
        start: TemplateArg,
        _0: Terminal(V.COMMA),
        continued: *const TemplateArgs,
    }),
    base: TemplateArg,
});

pub const Template = LOC(struct {
    _0: Terminal(V.TEMPLATE_DELIMITER),
    name: Terminal(V.IDENTIFIER),
    _1: Terminal(V.LEFT_BRACE),
    args: Optional(TemplateArgs),
    _2: Terminal(V.RIGHT_BRACE),
    html: HTML,
    _3: Terminal(V.TEMPLATE_DELIMITER),
});

test "Template with empty args" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "```Post()\n<div/>```";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, Template, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "Template with args" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "```Post(a: b, c: d)\n<div/>```";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, Template, tokens.items).success_result;

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}
