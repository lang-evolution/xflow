const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Between = Parser.Between;
const Reporter = @import("../Reporter.zig");
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");
const expr = @import("./expr.zig");
const Namespace = @import("../Preprocessor.zig").Namespace;

pub const HeadAttributeReduce = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    _1: Terminal(V.KEYWORD_REDUCE),
    _2: Terminal(V.LEFT_BRACE),
    reduce_function_add: expr.NamespacedIdentifier,
    _3: Terminal(V.COMMA),
    reduce_function_undo: expr.NamespacedIdentifier,
    _4: Terminal(V.COMMA),
    body_property: Terminal(V.IDENTIFIER),
    _5: Terminal(V.RIGHT_BRACE),
};

pub const HeadAttributeValue = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    value: expr.Value,
};

pub const HeadAtribute = union(enum) {
    reduce: HeadAttributeReduce,
    value: HeadAttributeValue,
    body_property: Terminal(V.IDENTIFIER),
};

pub const HeadAttributes = Separated(V.COMMA, HeadAtribute);

pub const HeadClause = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: HeadAttributes,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const BodyAttributeVar = struct {
    primary_key: Optional(Terminal(V.AT)),
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

pub const BodyAttribute = union(enum) {
    variable: BodyAttributeVar,
    value: expr.Value,
};

pub const BodyAttributes = Separated(V.COMMA, BodyAttribute);

pub const BodyClause = struct {
    namespaced_ident: expr.NamespacedIdentifier,
    _0: Terminal(V.LEFT_BRACE),
    attributes: BodyAttributes,
    _1: Terminal(V.RIGHT_BRACE),
};

pub const Body = Separated(V.COMMA, BodyClause);

pub const Rule = struct {
    head: HeadClause,
    _0: Terminal(V.CLAUSE_IMPLIES),
    body: Body,
    _1: Terminal(V.DOT),
};

test "Empty Clause Error" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "Asdf(a) :- B(@a: b, c: d), D().";
    // const reporter = try Reporter.init(alloc, rule_src);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, null, namespace)).tokens;
    const actual = Parser.parseLeaky(alloc, Rule, tokens.items, null, namespace);

    // try pretty.print(alloc, actual, .{});

    try testing.expectEqual(error.ParserFailed, actual);
}
