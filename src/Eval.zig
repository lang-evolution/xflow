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
const ItemOrBuiltinValue = RenderContext.ItemOrBuiltinValue;
const IdInstanceState = RenderContext.IdInstanceState;

pub fn evaluateValue(render_context: *RenderContext, var_context: usize, value_expr: expr.Value, id_instance_state: IdInstanceState) !ItemOrBuiltinValue {
    switch (value_expr) {
        .id_instance => |id_instance| {
            // if (id_instance_state.getStateAndUpdateUsed(id_instance.term_value.?, render_context)) |existing_state| {
            //     return .{ .builtin = .{ .id = existing_state } };
            // } else {
            return .{ .builtin = .{ .id = try id_instance_state.getExistingOrAdd(render_context, id_instance.term_value.?) } };
            // }
        },
        .quote => |quote| {
            return .{ .builtin = .{ .string = Preprocessor.copyIntoBuiltinString(quote.term_value.?) } };
        },
        .non_quote_value => |non_quote_value| {
            const prop_items = non_quote_value.property.sep_items;
            for (render_context.variables.slicedBuffer()) |variable| {
                if (variable.context == var_context) {
                    switch (variable.kind) {
                        .builtin => |builtin_variable| {

                            // Disable gen_id() function for now

                            const is_function = false;

                            // if (optToOpt(non_quote_value.call_w_braces)) |call_w_braces| {
                            //     is_function = true;
                            //     if (optToOpt(call_w_braces.call)) |_| {
                            //         return error.OnlyGenIdFunctionWithNoArgsSupported;
                            //     }
                            // }

                            if (is_function) {
                                if (prop_items.len > 1 or !std.mem.eql(u8, prop_items[0].term_value.?, "gen_id")) {
                                    return error.OnlyGenIdFunctionSupported;
                                } else {
                                    return .{ .builtin = .{ .id = std.crypto.random.int(u64) } };
                                }
                            } else {
                                if (std.mem.eql(u8, prop_items[0].term_value.?, variable.name)) {
                                    if (prop_items.len == 1) {
                                        if (variable.property) |_| {} else {
                                            return .{ .builtin = builtin_variable };
                                        }
                                    } else if (prop_items.len == 2) {
                                        if (variable.property) |variable_property| {
                                            if (std.mem.eql(u8, prop_items[1].term_value.?, variable_property)) {
                                                return .{ .builtin = builtin_variable };
                                            }
                                        }
                                    } else {
                                        return error.VariableHasTooManyProperties;
                                    }
                                }
                            }
                        },
                        .item => |item_variable| {
                            if (prop_items.len == 1 and std.mem.eql(u8, prop_items[0].term_value.?, variable.name)) {
                                return .{ .item = item_variable };
                            }
                        },
                    }
                }
            }

            var second_prop: []const u8 = "(none)";
            if (prop_items.len == 2) {
                second_prop = prop_items[1].term_value.?;
            }
            std.debug.print("var not found - {s} - {s} - context = {}\n", .{ prop_items[0].term_value.?, second_prop, var_context });
            return error.VariableNotFound;
        },
    }
}

pub fn loadQueryToVarContexts(render_context: *RenderContext, old_var_context: usize, for_expr_ptr: *const expr.ForExprPtr, id_instance_state: IdInstanceState) !void {
    const rule_name = for_expr_ptr.query_expr.head_clause_name.term_value.?;
    var binding_count: usize = 0;
    for (render_context.preprocessor.hashed_rules.items) |hashed_rule| {
        if (std.mem.eql(u8, hashed_rule.head_name, rule_name)) {
            binding_count = hashed_rule.head_attributes.len;
        }
    }

    render_context.derive.bindings.reset();

    const bindings = try render_context.derive.bindings.create();
    const item_bindings = try render_context.item_bindings.consumeMultiple(@truncate(binding_count));
    for (0..binding_count) |binding_index| {
        const binding = .{
            .matched = false,
            .fixed = false,
            .value = undefined,
        };
        bindings.*[binding_index] = binding;
        item_bindings[binding_index] = binding;
    }

    var hashed_rule: ?Preprocessor.HashedRule = null;
    for (render_context.preprocessor.hashed_rules.items) |inner_hashed_rule| {
        if (std.mem.eql(u8, inner_hashed_rule.head_name, rule_name)) {
            hashed_rule = inner_hashed_rule;
            break;
        }
    }

    if (optToOpt(for_expr_ptr.query_expr.query_vals)) |query_vals| {
        for (query_vals.sep_items) |query_val| {
            const field_name = query_val.name.term_value.?;
            var value: ?BuiltinValue = null;
            if (optToOpt(query_val.op_value)) |op_value| {
                value = (try evaluateValue(render_context, old_var_context, op_value.value, id_instance_state)).builtin;
            } else {
                const property_sep_items: []const Terminal(V.IDENTIFIER) = &.{query_val.name};
                // const value_expr = expr.Value{ .non_quote_value = .{ .property = .{ .sep_items = @constCast(property_sep_items) }, .call_w_braces = .none } };
                const value_expr = expr.Value{ .non_quote_value = .{ .property = .{ .sep_items = @constCast(property_sep_items) } } };
                value = (try evaluateValue(render_context, old_var_context, value_expr, id_instance_state)).builtin;
            }

            for (hashed_rule.?.head_attributes, 0..) |head_attribute, head_attribute_index| {
                if (std.mem.eql(u8, head_attribute, field_name)) {
                    const binding = .{
                        .matched = false,
                        .fixed = true,
                        .value = value.?,
                    };
                    bindings.*[head_attribute_index] = binding;
                    item_bindings[head_attribute_index] = binding;
                }
            }
        }
    }

    const derivations = try render_context.derive.deriveWithExistingBindings(hashed_rule.?, bindings.*);
    const diffs = try render_context.derive.calcDiffs(derivations, render_context.prev_unique_derivations.slicedBuffer());
    _ = pretty.print(std.heap.page_allocator, diffs, .{}) catch unreachable;
    render_context.prev_unique_derivations.copyFromOther(render_context.derive.unique_derivations);
    // const derivations = try render_context.derive.derive();

    render_context.query_render_contexts.reset();

    // add the derive terms to contexts

    for (0..render_context.derive.derivation_groups_used) |derivation_group| {
        const var_context = render_context.variable_contexts_used;
        var found_derivation = false;

        for (diffs) |derivation_diff| {
            switch (derivation_diff) {
                .remove => |_| {
                },
                .add => |derivation| {
                    if (derivation.group == derivation_group) {
                        try render_context.variables.append(.{
                            .context = var_context,
                            .name = for_expr_ptr.loop_var.term_value.?,
                            .property = derivation.field,
                            .kind = .{ .builtin = derivation.value },
                        });

                        if (!found_derivation) {

                            // Copy variables from old context to new context
                            for (render_context.variables.slicedBuffer()) |variable| {
                                if (variable.context == old_var_context) {
                                    try render_context.variables.append(.{
                                        .context = var_context,
                                        .name = variable.name,
                                        .property = variable.property,
                                        .kind = variable.kind,
                                    });
                                }
                            }

                            try render_context.variables.append(.{
                                .context = var_context,
                                .name = for_expr_ptr.loop_var.term_value.?,
                                .kind = .{
                                    .item = .{
                                        .rule_name = rule_name,
                                        .rule_bindings = @alignCast(item_bindings),
                                    },
                                },
                            });

                            found_derivation = true;
                            render_context.variable_contexts_used += 1;
                        }
                    }
                },
            }
        }

        if (found_derivation) {
            try render_context.query_render_contexts.append(var_context);
        }
    }
}

pub fn addFactsFromItems(render_context: *RenderContext, clause: Terminal(V.IDENTIFIER), var_context: usize, values_expr: expr.Values, id_instance_state: IdInstanceState) !void {
    const clause_hash = Preprocessor.hash(clause.term_value.?);

    var body_clause: ?Preprocessor.BodyClause = null;
    for (render_context.preprocessor.body_clauses.items) |inner_body_clause| {
        if (clause_hash.hash_out == inner_body_clause.name.hash_out) {
            body_clause = inner_body_clause;
            break;
        }
    }

    if (body_clause) |inner_body_clause| {
        if (values_expr.sep_items.len != inner_body_clause.fields.items.len) {
            return error.EvalClauseCountMismatch;
        } else {
            render_context.facts_to_add.reset();

            for (values_expr.sep_items, 0..) |value_expr, value_index| {
                const evaluated_value = (try evaluateValue(render_context, var_context, value_expr, id_instance_state)).builtin;
                for (render_context.preprocessor.check_body_fields.items) |check_body_field| {
                    if (check_body_field.index == value_index and clause_hash.hash_out == check_body_field.clause_hash.hash_out) {
                        try render_context.facts_to_add.append(.{
                            .field = check_body_field.field_hash,
                            .value = evaluated_value,
                        });
                    }
                }
            }

            try render_context.derive.addFacts(inner_body_clause.name, @alignCast(render_context.facts_to_add.slicedBuffer()));

            // _ = pretty.print(std.heap.page_allocator, try render_context.derive.derive(), .{}) catch unreachable;
        }
    } else {
        return error.EvalMissingClauseName;
    }
}

pub fn addFactsFromSaves(render_context: *RenderContext, var_context: usize, input_value: []const u8, save_expr_ptr: *const expr.SaveExprPtr, id_instance_state: IdInstanceState) !void {
    const new_builtin_string: BuiltinString = copyIntoBuiltinString(input_value);
    const underscore_value = RenderContext.Variable{
        .name = "save_input",
        .kind = .{ .builtin = .{ .string = new_builtin_string } },
    };
    const context_with_value = try render_context.addVariablesToContext(&.{underscore_value}, var_context);

    for (save_expr_ptr.sep_items) |save| {
        switch (save) {
            .ident => |ident| {
                _ = ident;
            },
            .query => |query| {
                _ = query;
            },
            .str => |str| {
                addFactsFromItems(render_context, str.name, context_with_value, str.params.*, id_instance_state) catch |err| {
                    std.debug.print("addFactsFromItems failed: {}\n", .{err});
                };
            },
        }
    }
}

pub fn printVariables(render_context: *RenderContext, var_context: usize) !void {
    for (render_context.variables.slicedBuffer()) |variable| {
        if (variable.context == var_context) {
            const prop = variable.property orelse "";
            std.debug.print("{s} - {s}\n", .{ variable.name, prop });
        }
    }
}

pub fn removeFactsFromDelete(render_context: *RenderContext, var_context: usize, delete_expr_ptr: *const expr.DeleteExprPtr, id_instance_state: IdInstanceState) !void {
    for (delete_expr_ptr.*.sep_items) |struct_or_from| {
        switch (struct_or_from) {
            .str => |str| {
                const body_clause_hash = Preprocessor.hash(str.name.term_value.?);
                var fields: [Preprocessor.max_fields]struct { hash: Preprocessor.Hash, value: BuiltinValue } = undefined;

                for (str.params.sep_items, 0..) |param, param_index| {
                    const value = (try evaluateValue(render_context, var_context, param, id_instance_state)).builtin;
                    for (render_context.preprocessor.body_clauses.items) |body_clause| {
                        if (body_clause_hash.hash_out == body_clause.name.hash_out) {
                            for (body_clause.fields.items, 0..) |body_clause_field, body_clause_field_index| {
                                if (param_index == body_clause_field_index) {
                                    fields[param_index] = .{
                                        .hash = body_clause_field.field,
                                        .value = value,
                                    };
                                }
                            }
                        }
                    }
                }

                const sliced_fields = fields[0..str.params.sep_items.len];

                outer: for (0..render_context.derive.fact_groups_used) |fact_group| {
                    for (render_context.derive.facts.slicedBuffer()) |fact| {
                        if (fact.group == fact_group) {
                            if (fact.body_clause.hash_out != body_clause_hash.hash_out) {
                                continue :outer;
                            }

                            for (sliced_fields) |field| {
                                if (fact.field.hash_out == field.hash.hash_out and !std.meta.eql(field.value, fact.value)) {
                                    continue :outer;
                                }
                            }
                        }
                    }

                    for (render_context.derive.facts.slicedBuffer()) |*fact| {
                        if (fact.group == fact_group) {
                            fact.deleted = true;
                        }
                    }
                }
            },
            .from => |from| {
                _ = from;
            },
        }
    }
}
