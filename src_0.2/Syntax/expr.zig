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
const AntiLoop = Parser.AntiLoop;
const Namespace = @import("../Preprocessor.zig").Namespace;

pub const Operation = union(enum) {
    double_equals: Terminal(V.DOUBLE_EQUALS),
    not_equals: Terminal(V.NOT_EQUALS),
    less_than: Terminal(V.LESS_THAN),
    less_than_or_eq: Terminal(V.LESS_THAN_OR_EQ),
    greater_than: Terminal(V.GREATER_THAN),
    greater_than_or_eq: Terminal(V.GREATER_THAN_OR_EQ),

    divide: Terminal(V.FORWARD_SLASH),
    multiply: Terminal(V.STAR),
    add: Terminal(V.PLUS),
    subtract: Terminal(V.MINUS),
    modulus: Terminal(V.PERCENT),
};

pub fn MathOps(comptime T: type) type {
    const MaybeBraces = union(enum) {
        braces: struct {
            _0: Terminal(V.LEFT_BRACE),
            value: T,
            _1: Terminal(V.RIGHT_BRACE),
        },
        no_braces: T,
    };

    const MathOp = struct {
        left: MaybeBraces,
        op: Operation,
        right: MaybeBraces,
    };

    return AntiLoop(MathOp);
}

pub const Property = Separated(V.DOT, Terminal(V.IDENTIFIER));

pub const NamespacedIdentifier = Separated(V.DOT, Terminal(V.IDENTIFIER));

pub const Values = Separated(V.COMMA, Value);

pub const Boolean = union(enum) {
    value_true: Terminal(V.KEYWORD_TRUE),
    value_false: Terminal(V.KEYWORD_FALSE),
};

pub const LiteralValues = Separated(V.COMMA, LiteralValue);

pub const LiteralValue = union(enum) {
    string: Terminal(V.QUOTED_TEXT),
    int: Terminal(V.INTEGER),
    boolean: Boolean,
    float: Terminal(V.FLOAT),
};

pub const NotValue = struct {
    _0: Terminal(V.NOT),
    value: *const Value,
};

pub const Value = union(enum) {
    math_op: MathOps(Value),
    id_instance: Terminal(V.ID_INSTANCE),
    prop_or_call: PropOrCallValue,
    literal: LiteralValue,
    not: NotValue,
};

pub const PropOrCallValue = struct {
    property: Property,
    call_w_braces: Optional(struct {
        _0: Terminal(V.LEFT_BRACE),
        call: Optional(*const Values),
        _1: Terminal(V.RIGHT_BRACE),
    }),
};

pub const QueryVal = struct {
    name: Terminal(V.IDENTIFIER),
    op_value: Optional(struct {
        _0: Terminal(V.COLON),
        value: Value,
    }),
};

pub const QueryVals = Separated(V.COMMA, QueryVal);

pub const Query = struct {
    namespaced_head_clause_name: NamespacedIdentifier,
    _0: Terminal(V.LEFT_CURLY_BRACE),
    query_vals: Optional(QueryVals),
    _1: Terminal(V.RIGHT_CURLY_BRACE),
};

pub const SortVal = struct {
    sort_by: Value,
    invert: Optional(Value),
};

pub const SortVals = Separated(V.COMMA, SortVal);

pub const SortExpr = struct {
    _0: Terminal(V.KEYWORD_SORT),
    _1: Terminal(V.LEFT_BRACE),
    sort_vals: SortVals,
    _2: Terminal(V.RIGHT_BRACE),
};

pub const PageVals = Separated(V.COMMA, Value);

pub const PageExpr = struct {
    _0: Terminal(V.KEYWORD_PAGE),
    _1: Terminal(V.LEFT_BRACE),
    page_index: Value,
    _2: Terminal(V.COMMA),
    page_size: Value,
    _3: Terminal(V.RIGHT_BRACE),
};

pub const ForExprPtr = struct {
    loop_var: Terminal(V.IDENTIFIER),
    _0: Terminal(V.KEYWORD_IN),
    query_expr: Query,
    sort: Optional(SortExpr),
    page: Optional(PageExpr),
};

pub const ForExpr = struct {
    ptr: *const ForExprPtr,
};

pub const BindExpr = Value;

// pub const InitAs = struct {
//     value: Value,
//     _0: Terminal(V.KEYWORD_AS),
//     var_name: Terminal(V.IDENTIFIER),
// };

// pub const InitExpr = Separated(V.COMMA, InitAs);

pub const SaveOrDeleteStruct = struct {
    namespaced_id: NamespacedIdentifier,
    _0: Terminal(V.LEFT_BRACE),
    params: *const Values,
    _1: Terminal(V.RIGHT_BRACE),
};

// pub const DeleteFromSections = Separated(V.KEYWORD_AND, Terminal(V.IDENTIFIER));

// pub const DeleteFrom = struct {
//     sections: DeleteFromSections,
//     _0: Terminal(V.KEYWORD_FROM),
//     var_name: Terminal(V.IDENTIFIER),
// };

// pub const DeleteStructOrFrom = union(enum) {
//     str: SaveOrDeleteStruct,
//     from: DeleteFrom,
// };

// pub const DeleteExprPtr = Separated(V.COMMA, DeleteStructOrFrom);

// pub const DeleteExpr = struct {
//     ptr: *const DeleteExprPtr,
// };

pub const SaveStructOrQuery = union(enum) {
    // ident: struct {
    //     ident: Terminal(V.IDENTIFIER),
    //     _0: Terminal(V.KEYWORD_AS),
    //     namespaced_var_name: NamespacedIdentifier,
    // },
    // query: struct {
    //     query: Query,
    //     _0: Terminal(V.KEYWORD_AS),
    //     namespaced_var_name: NamespacedIdentifier,
    // },
    str: SaveOrDeleteStruct,
};

pub const SaveExprPtr = Separated(V.COMMA, SaveStructOrQuery);

pub const SaveExpr = struct {
    ptr: *const SaveExprPtr,
};

pub fn End(expr: type) type {
    return struct {
        expr: expr,
        _0: Terminal(V.EOF),
    };
}

test "ForExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "comment_form in CommentForm{ session, post_id: &post_id }";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, End(ForExpr), tokens.items, reporter, namespace);

    // try pretty.print(alloc, actual, .{});

    _ = actual;
}

// test "DeleteExpr" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const rule_src = "CommentId and CommentBody from comment_form";
//     const reporter = try Reporter.init(alloc, rule_src);

//     const tokens = (try Scanner.scan(alloc, rule_src, reporter)).tokens;
//     const actual = try Parser.parseLeaky(alloc, End(DeleteExpr), tokens.items, reporter);

//     // try pretty.print(alloc, actual, .{});

//     _ = actual;
// }

// test "InitExpr" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const rule_src = "'asdf' as var0, other as somethingelse";
//     const reporter = try Reporter.init(alloc, rule_src);

//     const tokens = (try Scanner.scan(alloc, rule_src, reporter)).tokens;
//     const actual = try Parser.parseLeaky(alloc, End(InitExpr), tokens.items, reporter);

//     // try pretty.print(alloc, actual, .{});

//     _ = actual;
// }

test "SaveExpr" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const rule_src = "asdf(''), PostBody(session, _value), PostForm{ session, asdf: g } as Post";
    const rule_src = "asdf(''), PostBody(session, _value)";
    const reporter = try Reporter.init(alloc);
    const namespace = Namespace.srcOnly(rule_src);

    const tokens = (try Scanner.scan(alloc, rule_src, reporter, namespace)).tokens;
    const actual = try Parser.parseLeaky(alloc, End(SaveExpr), tokens.items, reporter, namespace);

    // try pretty.print(alloc, actual, .{});

    _ = actual;
}
