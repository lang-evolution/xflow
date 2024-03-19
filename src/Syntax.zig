const std = @import("std");
const testing = std.testing;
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
const import = @import("./Syntax/import.zig");
const Reporter = @import("./Reporter.zig");
const function = @import("./Syntax/function.zig");
const migration = @import("./Syntax/migration.zig");
const Test = @import("./Syntax/test.zig").Test;
pub const Rule = rule.Rule;
pub const Template = template.Template;
pub const Import = import.Import;
pub const Function = function.Function;
pub const Migrations = migration.Migrations;

pub const Namespace = struct {
    _0: Terminal(V.KEYWORD_NAMESPACE),
    name: Terminal(V.IDENTIFIER),
    _2: Terminal(V.LEFT_CURLY_BRACE),
    items: []const Item,
    _3: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const Item = union(enum) {
    test_variant: Test,
    migrations: Migrations,
    function: Function,
    import: Import,
    rule: Rule,
    template: Template,
    namespace: Namespace,
};

pub const XFlowFile = struct {
    items: []const Item,
    end_of_file: Terminal(V.EOF),
};

test "refAllDecls" {
    testing.refAllDecls(@This());
}

test "XFlow File" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "A(a: b) :- B(@a: b, c: d). G(a: b) :- F(@a: b, c: d).\n ```Post()<div/>```";
    const rule_src = @embedFile("./parser_examples/forms.xfl");
    const reporter = try Reporter.init(alloc, rule_src);

    const scan = try Scanner.scan(alloc, rule_src, reporter);
    // try pretty.print(alloc, scan.lexical_errors, .{});
    const actual = try Parser.parseLeaky(alloc, XFlowFile, scan.tokens.items, reporter);

    _ = actual;
    // try pretty.print(alloc, actual, .{});
}
