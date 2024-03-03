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
    query_vals: ?[]QueryVal,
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
    var query_vals: ?[]QueryVal = null;
    query_vals = query_vals;

    switch (query.loc_value.bind_vals.loc_value) {
        .some => |some| {
            var inner_query_vals = std.ArrayList(QueryVal).init(allocator);
            const syn_query_vals = Lean.flatten(allocator, expr.QueryVal, some.loc_value.query_vals);
            for (syn_query_vals.items) |syn_query_val| {
                var value: ?Value = null;

                switch (syn_query_val.loc_value.op_value.loc_value) {
                    .some => |inner_some| {
                        value = try valueFromSyntax(allocator, inner_some.loc_value.value);
                    },
                    else => {},
                }

                try inner_query_vals.append(.{
                    .name = toLField(syn_query_val.loc_value.name),
                    .value = value,
                });
            }
            query_vals = inner_query_vals.items;
        },
        else => {},
    }

    return .{
        .head_clause_name = toLField(query.loc_value.head_clause_name),
        .query_vals = query_vals,
    };
}

pub fn valueFromSyntax(allocator: std.mem.Allocator, value: expr.Value) !Value {
    switch (value.loc_value) {
        .quote => |quote| {
            return .{ .quote = toLField(quote) };
        },
        .non_quote_value => |non_quote_value| {
            var property = std.ArrayList(LField).init(allocator);
            const syn_property = Lean.flatten(allocator, Terminal(V.IDENTIFIER), non_quote_value.loc_value.property);
            for (syn_property.items) |syn_property_field| {
                try property.append(toLField(syn_property_field));
            }

            var call: ?[]Value = null;
            switch(non_quote_value.loc_value.call_w_braces.loc_value) {
                .some => |some| {
                    switch(some.loc_value.call.loc_value) {
                        .some => |inner_some| {
                            // var call_values = std.ArrayList(Value).init(allocator);
                            call = call;
                            _ = inner_some;
                        },
                        else => {},
                    }
                },
                else => {},
            }

            return .{
                .non_quote_value = .{
                    .property = property.items,
                    .call = call,
                },
            };
        },
    }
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
    // _ = try saveFromSyntax(undefined, undefined);
}
