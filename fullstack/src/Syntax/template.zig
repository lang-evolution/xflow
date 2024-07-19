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
const html = @import("./html.zig");
const HTML = html.HTML;
const expr = @import("./expr.zig");
const Namespace = @import("../Preprocessor.zig").Namespace;

pub const TemplateArg = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: expr.Property,
};

pub const TemplateArgs = Separated(V.COMMA, TemplateArg);

pub const Template = struct {
    _0: Terminal(V.TEMPLATE_DELIMITER),
    name: Terminal(V.IDENTIFIER),
    _1: Terminal(V.LEFT_BRACE),
    args: Optional(TemplateArgs),
    _2: Terminal(V.RIGHT_BRACE),
    html: HTML,
    _3: Terminal(V.TEMPLATE_DELIMITER),
};

test "Template with empty args" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "```Post()\n<div/>```";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, Template, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}

test "Template with args" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "```Post(post: Post)\n```";
    const rule_src = "```Post(a: b, c: d)\n<div/>```";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, Template, tokens.items, reporter, namespace);

    _ = actual;

    // try pretty.print(alloc, actual, .{});
}
