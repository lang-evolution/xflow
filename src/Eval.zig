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
const Chameleon = @import("chameleon").Chameleon;
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinString = Preprocessor.BuiltinString;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;
const optToOpt = Parser.optToOpt;

pub fn evaluateValue(render_context: *RenderContext, var_context: usize, value_expr: expr.Value) !BuiltinValue {
    switch (value_expr) {
        .quote => |quote| {
            return .{ .string = Preprocessor.copyIntoBuiltinString(quote.term_value.?) };
        },
        .non_quote_value => |non_quote_value| {
            const prop_items = non_quote_value.property.sep_items;
            for (render_context.variables.sliced_buffer()) |variable| {
                if (variable.context == var_context) {
                    var is_function = false;

                    if (optToOpt(non_quote_value.call_w_braces)) |call_w_braces| {
                        is_function = true;
                        if (optToOpt(call_w_braces.call)) |_| {
                            return error.OnlyGenIdFunctionWithNoArgsSupported;
                        }
                    }

                    if (is_function) {
                        if (prop_items.len > 1 or !std.mem.eql(u8, prop_items[0].term_value.?, "gen_id")) {
                            return error.OnlyGenIdFunctionSupported;
                        } else {
                            return .{ .id = std.crypto.random.int(u64) };
                        }
                    } else {
                        if (std.mem.eql(u8, prop_items[0].term_value.?, variable.name)) {
                            if (prop_items.len == 1) {
                                if (variable.property) |_| {} else {
                                    return variable.value;
                                }
                            } else if (prop_items.len == 2) {
                                if (variable.property) |variable_property| {
                                    if (std.mem.eql(u8, prop_items[1].term_value.?, variable_property)) {
                                        return variable.value;
                                    }
                                }
                            } else {
                                return error.VariableHasTooManyProperties;
                            }
                        }
                    }
                }
            }

            return error.VariableNotFound;
        },
    }
}

pub fn loadQueryToVarContexts(render_context: *RenderContext, for_expr: expr.ForExpr) !void {
    render_context.query_render_contexts.reset();
    const derived_terms = try render_context.derive.derive();

    // const hash = Preprocessor.hash;

    // try render_context.derive.addFact(.{ .rule = hash("PostId"), .field = hash("session"), .value = .{ .session = 100 } });
    // try render_context.derive.addFact(.{ .rule = hash("PostId"), .field = hash("id"), .value = .{ .id = 1 } });
    // try render_context.derive.addFact(.{ .rule = hash("PostName"), .field = hash("session"), .value = .{ .session = 100 } });
    // try render_context.derive.addFact(.{ .rule = hash("PostName"), .field = hash("name"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("Post1") } });
    // try render_context.derive.addFact(.{ .rule = hash("PostBody"), .field = hash("session"), .value = .{ .session = 100 } });
    // try render_context.derive.addFact(.{ .rule = hash("PostBody"), .field = hash("body"), .value = .{ .string = Preprocessor.copyIntoBuiltinString("some interesting info") } });
    

        std.debug.print("terms: {}\n", .{derived_terms.len});
    for (derived_terms) |term| {
        std.debug.print("term: {}\n", .{term});
    }
    _ = for_expr;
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
            return error.EvalClauseCountMismatch;
        } else {
            for (values_expr.sep_items, 0..) |value_expr, value_index| {
                const evaluated_value = try evaluateValue(render_context, var_context, value_expr);
                for (render_context.preprocessor.check_body_fields.items) |check_body_field| {
                    if (check_body_field.index == value_index and clause_hash.hash_out == check_body_field.clause_hash.hash_out) {
                        try render_context.derive.addFact(.{ .body_clause = check_body_field.rule_hash, .field = check_body_field.field_hash, .value = evaluated_value });
                    }
                }
            }
        }
    } else {
        return error.EvalMissingClauseName;
    }
}

pub fn addFactsFromSaves(render_context: *RenderContext, var_context: usize, input_value: []const u8, save_expr: expr.SaveExpr) !void {
    const new_builtin_string: BuiltinString = copyIntoBuiltinString(input_value);
    const underscore_value = RenderContext.Variable{ .name = "_value", .value = .{ .string = new_builtin_string } };
    const context_with_value = try render_context.addVariablesToContext(&.{underscore_value}, var_context);

    for (save_expr.ptr.sep_items) |save| {
        switch (save) {
            .ident => |ident| {
                _ = ident;
            },
            .query => |query| {
                _ = query;
            },
            .str => |str| {
                addFactsFromItems(render_context, str.name, context_with_value, str.params.*) catch |err| {
                    std.debug.print("addFactsFromItems failed: {}\n", .{err});
                };
            },
        }
    }

    // render_context.derive.addFact( // TODO
}
