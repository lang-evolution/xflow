const std = @import("std");
const testing = std.testing;
const expr = @import("../Syntax/expr.zig");
const LOC = @import("../Location.zig").LOC;
const Lean = @import("../Lean.zig");
const Scanner = @import("../Scanner.zig");
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Token = @import("../Token.zig");
const V = Token.Variant;
const LField = Lean.LField;
const toLField = Lean.toLField;

pub const NonQuoteValue = struct {
    property: []LField,
    call: ?[]Value,
};

pub const Value = union(enum) {
    quote: LField,
    non_quote_value: NonQuoteValue,
};

pub const QueryVal = struct {
    name: LField,
    value: ?Value,
};

pub const Query = struct {
    head_clause_name: LField,
    bind_vals: ?[]QueryVal,
};

pub const SaveValueOrQuery = union(enum) {
    query: struct {
        query: Query,
        var_name: LField,
    },
    value: struct {
        value: Value,
        var_name: ?LField,
    },
};

pub const SaveExpr = []SaveValueOrQuery;

pub fn queryFromSyntax(allocator: std.mem.Allocator, query: expr.Query) !Query {
    _ = allocator;
    _ = query;
    return undefined;
}

pub fn valueFromSyntax(allocator: std.mem.Allocator, query: expr.Value) !Value {
    _ = allocator;
    _ = query;
    return undefined;
}

pub fn saveFromSyntax(allocator: std.mem.Allocator, save_expr: expr.SaveExpr) !SaveExpr {
    var save_or_value_queries = std.ArrayList(SaveValueOrQuery).init(allocator);
    const syn_save_or_value_queries = Lean.flatten(allocator, expr.SaveValueOrQuery, save_expr);
    for (syn_save_or_value_queries.items) |syn_save_or_value_query| {
        switch (syn_save_or_value_query.loc_value) {
            .query => |query| {
                try save_or_value_queries.append(.{
                    .query = .{ .query = try queryFromSyntax(allocator, query.loc_value.query), .var_name = toLField(query.loc_value.var_name) },
                });
            },
            .value => |value| {
                var var_name: ?LField = null;
                switch (value.loc_value.op_var_name.loc_value) {
                    .some => |some| {
                        var_name = toLField(some.loc_value.var_name);
                    },
                    else => {},
                }
                try save_or_value_queries.append(.{
                    .value = .{ .value = try valueFromSyntax(allocator, value.loc_value.value), .var_name = var_name },
                });
            },
        }
    }

    return save_or_value_queries.items;
}

test {
    _ = try saveFromSyntax(undefined, undefined);
}
