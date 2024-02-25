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

pub const Property = LOC(union(enum) {
    continuation: LOC(struct {
        start: Terminal(V.IDENTIFIER),
        _0: Terminal(V.DOT),
        continued: *const Property,
    }),
    base: Terminal(V.IDENTIFIER),
});

pub const Value = LOC(struct {
    property: Property,
    call_w_braces: Optional(LOC(struct {
        _0: Terminal(V.LEFT_BRACE),
        call: Optional(*const Value),
        _1: Terminal(V.RIGHT_BRACE),
    })),
});

pub const QueryVal = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    op_value: Optional(LOC(struct {
        _0: Terminal(V.COLON),
        value: Value,
    })),
});

pub const QueryVals = LOC(union(enum) {
    continuation: LOC(struct {
        start: QueryVal,
        _0: Terminal(V.COMMA),
        continued: *const QueryVals,
    }),
    base: QueryVal,
});

pub const Query = LOC(struct {
    head_clause_name: Terminal(V.IDENTIFIER),
    bind_vals: Optional(LOC(struct {
        _0: Terminal(V.LEFT_CURLY_BRACE),
        query_vals: QueryVals,
        _1: Terminal(V.RIGHT_CURLY_BRACE),
    })),
});

pub const ForExpr = LOC(struct {
    loop_var: Terminal(V.IDENTIFIER),
    _0: Terminal(V.KEYWORD_IN),
    query_expr: Query,
});

pub const DeleteExpr = Value;

pub const InitExpr = LOC(struct {
    value: Value,
    _0: Terminal(V.KEYWORD_AS),
    var_name: Terminal(V.IDENTIFIER),
});

fn End(expr: type) type {
    return LOC(struct {
        expr: expr,
        _0: Terminal(V.EOF),
    });
}

test "ForExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "comment_form in CommentForm{ session, post_id: get_id() }";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, End(ForExpr), tokens.items);

    // try pretty.print(alloc, actual, .{});

    _ = actual.success_result;
}

test "DeleteExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "comment_form";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, End(DeleteExpr), tokens.items);

    // try pretty.print(alloc, actual, .{});

    _ = actual.success_result;
}

test "InitExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "asdf() as var0";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, End(InitExpr), tokens.items);

    // try pretty.print(alloc, actual, .{});

    _ = actual.success_result;
}
