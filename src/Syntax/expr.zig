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

pub const Property = SepBy(V.DOT, Terminal(V.IDENTIFIER), struct { *const Property });

pub const Values = SepBy(V.COMMA, Value, struct { *const Values });

pub const Value = LOC(union(enum) {
    quote: Terminal(V.QUOTED_TEXT),
    non_quote_value: NonQuoteValue,
});

pub const NonQuoteValue = LOC(struct {
    property: Property,
    call_w_braces: Optional(LOC(struct {
        _0: Terminal(V.LEFT_BRACE),
        call: Optional(*const Values),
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

pub const QueryVals = SepBy(V.COMMA, QueryVal, struct { *const QueryVals });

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

pub const InitAs = LOC(struct {
    value: Value,
    _0: Terminal(V.KEYWORD_AS),
    var_name: Terminal(V.IDENTIFIER),
});

pub const InitExpr = SepBy(V.COMMA, InitAs, struct { *const InitExpr });

pub const SaveValueOrQuery = LOC(union(enum) {
    query: LOC(struct {
        query: Query,
        _0: Terminal(V.KEYWORD_AS),
        var_name: Terminal(V.IDENTIFIER),
    }),
    value: LOC(struct {
        value: Value,
        op_var_name: Optional(LOC(struct {
            _0: Terminal(V.KEYWORD_AS),
            var_name: Terminal(V.IDENTIFIER),
        })),
    }),
});

pub const SaveExpr = SepBy(V.COMMA, SaveValueOrQuery, struct { *const SaveExpr });

pub fn End(expr: type) type {
    return LOC(struct {
        expr: expr,
        _0: Terminal(V.EOF),
    });
}

test "ForExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "comment_form in CommentForm{ session, post_id: get_id('') }";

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

    const rule_src = "asdf.B() as var0, other as somethingelse";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, End(InitExpr), tokens.items);

    // try pretty.print(alloc, actual, .{});

    _ = actual.success_result;
}

test "SaveExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "asdf.B() as some, PostBody(session, _value), PostForm{ session, asdf: g } as Post";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const actual = Parser.parseLeaky(alloc, End(SaveExpr), tokens.items);

    // try pretty.print(alloc, actual, .{});

    _ = actual.success_result;
}
