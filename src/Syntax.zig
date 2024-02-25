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
const rule = @import("./Syntax/rule.zig");
const template = @import("./Syntax/template.zig");
const html = @import("./Syntax/html.zig");
pub const Rule = rule.Rule;
pub const Template = template.Template;

pub const Definition = LOC(union(enum) {
    rule: Rule,
    template: Template,
});

pub const XFlowFile = LOC(struct {
    definitions: LOC([]const Definition),
    end_of_file: Terminal(V.EOF),
});

test "refAllDecls" {
    testing.refAllDecls(@This());
}

test "XFlow File" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "A(a: b) :- B(@a: b, c: d). G(a: b) :- F(@a: b, c: d).\n ```Post()<div/>```";
    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    // try pretty.print(alloc, scan.lexical_errors, .{});
    const actual = Parser.parseLeaky(alloc, XFlowFile, scan.tokens.items);

    // _ = actual.success_result;
    try pretty.print(alloc, actual, .{});
}
