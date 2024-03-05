const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const RenderContext = @import("./RenderContext.zig");
const Derive = @import("./Derive.zig");
const Location = @import("./Location.zig");
const pretty = @import("pretty");
const Parser = @import("./Parser.zig");
const Token = @import("./Token.zig");
const Terminal = Parser.Terminal;
const V = Token.Variant;
const Preprocessor = @import("./Preprocessor.zig");

pub fn evaluateValue(render_context: *RenderContext, var_context: usize, value_expr: expr.Value) !Derive.Value {
    _ = render_context;
    _ = var_context;

    switch (value_expr) {
        .quote => |quote| {
            return .{ .string = quote.term_value.? };
        },
        .non_quote_value => |non_quote_value| {
            _ = non_quote_value;
            // return .{ .err = .{ .message = "Non quoted values not supported yet",
        },
    }

    return error.NonQuoteValueNotSupported;
}

pub fn addFactsFromItems(render_context: *RenderContext, clause: Terminal(V.IDENTIFIER), var_context: usize, values_expr: expr.Values) !void {
    const clause_hash = Preprocessor.hash(clause.term_value.?);

    var body_clause: ?Preprocessor.BodyClause = null;
    for (render_context.preprocessor.body_clauses.items) |inner_body_clause| {
        if (clause_hash.hash_out == inner_body_clause.rule.hash_out) {
            body_clause = inner_body_clause;
            break;
        }
    }

    if (body_clause) |inner_body_clause| {
        if (values_expr.sep_items.len != inner_body_clause.fields.items.len) {
            try render_context.reporter.evalClauseMismatch(clause, inner_body_clause.fields.items.len, values_expr.sep_items.len);
        } else {
            std.debug.print("found body clause: {}\n", .{inner_body_clause});
            _ = var_context;
            // _ = values_expr;
            // for (values_expr.sep_items, 0..) |value_expr, value_index| {
            //     switch (evaluateValue(render_context, var_context, value_expr)) {
            //         .success => |success_value| {
            //             const field_hash = inner_hashed_rule.head_attribute_hashes[value_index];
            //         },
            //         .err => |err| {
            //             return err;
            //         },
            //     }
            // }
        }
    } else {
        try render_context.reporter.evalClauseMissing(clause);
    }
}

pub fn addFactsFromSaves(render_context: *RenderContext, var_context: usize, input_value: []const u8, save_expr: expr.SaveExpr) !void {
    const underscore_value = .{ .name = "_value", .value = .{ .string = input_value } };
    const context_with_value = render_context.addVariablesToContext(&.{underscore_value}, var_context);

    // _ = save_expr;
    // try pretty.print(std.heap.page_allocator, save_expr, .{});
    for (save_expr.ptr.sep_items) |save| {
        switch (save) {
            .ident => |ident| {
                _ = ident;
            },
            .query => |query| {
                _ = query;
            },
            .str => |value| {
                _ = value;
                _ = context_with_value;
                // // TODO handle 'as'
                // switch (value.value) {
                //     .non_quote_value => |non_quote_value| {
                //         const property = non_quote_value.property.sep_items;
                //         if (property.len == 1) {
                //             const rule = property[0];

                //             switch (non_quote_value.call_w_braces) {
                //                 .some => |some| {
                //                     switch (some.call) {
                //                         .some => |inner_some| {
                //                             addFactsFromItems(render_context, rule, context_with_value, inner_some.*) catch |err| {
                //                                 std.debug.print("addFactsFromItems failed: {}\n", .{err});
                //                             };
                //                         },
                //                         .none => {
                //                             // Error
                //                         },
                //                     }
                //                 },
                //                 .none => {
                //                     // Error
                //                 },
                //             }
                //         } else {
                //             // Error
                //         }
                //     },
                //     .quote => {
                //         // Not implemented
                //     },
                // }
            },
        }
    }

    // render_context.derive.addFact( // TODO
}
