const std = @import("std");
const testing = std.testing;
const Preprocessor = @import("./Preprocessor.zig");
const Reporter = @import("./Reporter.zig");
const Importer = @import("./Importer.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Namespace = Preprocessor.Namespace;
const QueryTest = @import("./Syntax/test.zig").QueryTest;
const QueryTestClause = @import("./Syntax/test.zig").QueryTestClause;
const max_fields = Preprocessor.max_fields;
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinString = Preprocessor.BuiltinString;
const Migrator = @import("./Migrator.zig");
const Evaluator = @import("./Evaluator.zig");
const Parser = @import("./Parser.zig");
const rule = @import("./Syntax/rule.zig");
const expr = @import("./Syntax/expr.zig");
const function = @import("./Syntax/function.zig");
const Token = @import("./Token.zig");
const Location = @import("./Location.zig");
const pretty = @import("pretty");
const V = Token.Variant;
const Terminal = Parser.Terminal;
const optToOpt = Parser.optToOpt;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;

// const max_inputs = 1024 * 32;
// const max_outputs = 1024 * 32;
const max_inputs = 1024 * 2;
const max_outputs = 1024 * 2;
const max_expected_outputs = 128;

const QueryEngine = @This();

const SortFields = DoubleSlice(InvertableSortField, max_fields);
const Inputs = DoubleSlice(Input, max_inputs);
const Outputs = DoubleSlice(Output, max_outputs);
const InputFields = DoubleSlice(BuiltinValue, max_fields);
const OutputFields = DoubleSlice(?BuiltinValue, max_fields);
const ExpectedOutputs = DoubleSlice(ExpectedOutput, max_expected_outputs);

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,
sort_fields: SortFields,
page: Page,
inputs: Inputs,
outputs: Outputs,
expected_outputs: ExpectedOutputs,

pub const PrimaryKeyValue = struct {
    key_hash: u64,
    values_hash: u64,
};

pub const Input = struct {
    rule_hash: u64,
    clause_hash: u64,
    primary_keys_hash: u64,
    non_reduce_primary_keys_hash: u64,
    active: bool,
    part_of_last_scan: bool,
    fields: InputFields,
};

pub const Output = struct {
    rule_hash: u64,
    clause_hash: u64,
    primary_keys_hash: u64,
    non_reduce_primary_keys_hash: u64,
    fields: OutputFields,
    active: bool,
};

pub const ExpectedOutput = struct {
    location: Location,
    fields: OutputFields,
    active: bool,
};

pub const InvertableSortField = struct {
    index: usize,
    invert: bool,
};

pub const Page = struct {
    page: usize,
    size: usize,

    pub const default = .{
        .page = 0,
        .size = std.math.maxInt(usize),
    };
};

fn potentialOutputs(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    self.outputs.reset();

    outer: for (self.inputs.slicedBuffer()) |*input| {
        if (input.rule_hash != calcRuleHash(namespaced_rule)) {
            continue;
        }

        for (self.outputs.slicedBuffer()) |*output| {
            if (output.non_reduce_primary_keys_hash == input.non_reduce_primary_keys_hash and output.rule_hash == input.rule_hash) {
                // if (output.non_reduce_primary_keys_hash == input.non_reduce_primary_keys_hash and output.rule_hash == input.rule_hash) {
                continue :outer;
            }
        }

        var inner_output = try self.outputs.create();
        inner_output.primary_keys_hash = input.primary_keys_hash;
        inner_output.non_reduce_primary_keys_hash = input.non_reduce_primary_keys_hash;
        inner_output.rule_hash = input.rule_hash;
        inner_output.active = false;
        for (inner_output.fields.buffer) |*field| {
            field.* = null;
        }
    }
}

// loop over inputs
// add an output for every unique primary_keys_hash input

// loop over inputs
// if the primary_keys_hash is the same
// loop over the fields of the input
// if a field exists in the rule head, set it at that index of the output

fn performJoinsAndAggregations(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    for (self.inputs.slicedBuffer()) |*input| {
        var body_clause: ?rule.BodyClause = undefined;

        for (namespaced_rule.value.body.sep_items) |*inner_body_clause| {
            if (input.clause_hash == Preprocessor.calcNamespacedIdentHash(inner_body_clause.namespaced_ident)) {
                body_clause = inner_body_clause.*;
            }
        }

        if (body_clause) |inner_body_clause| {
            for (self.outputs.slicedBuffer()) |*output| {
                if (input.non_reduce_primary_keys_hash == output.non_reduce_primary_keys_hash and input.rule_hash == output.rule_hash) {
                    for (input.fields.slicedBuffer(), 0..) |input_field, input_field_index| {
                        const body_clause_attribute = inner_body_clause.attributes.sep_items[input_field_index];
                        const head_attributes = namespaced_rule.value.head.attributes;

                        for (head_attributes.sep_items, 0..) |head_attribute, head_attribute_index| {
                            switch (head_attribute) {
                                .body_property => |*body_property| {
                                    if (std.mem.eql(u8, body_property.term_value.?, body_clause_attribute.variable.name.term_value.?)) {
                                        output.fields.buffer[head_attribute_index] = input_field;

                                        output.active = true;
                                        output.fields.used = @intCast(head_attributes.sep_items.len);
                                    }
                                },
                                .reduce => |reduce| {
                                    if (std.mem.eql(u8, reduce.body_property.term_value.?, body_clause_attribute.variable.name.term_value.?)) {
                                        const var_context = try self.evaluator.var_contexts.create();
                                        var_context.variables.reset();

                                        if (output.fields.buffer[head_attribute_index]) |_| {} else {
                                            const starting_value = try self.evaluator.evalValue(namespaced_rule.namespace, reduce.init_value, &var_context.variables);
                                            output.fields.buffer[head_attribute_index] = starting_value;
                                        }

                                        const namespaced_inner_function = try self.preprocessor.namespacedIdentifierMatchesDeclaration(function.Function, namespaced_rule.namespace, reduce.reduce_function);
                                        const inner_function = namespaced_inner_function.value;
                                        const prev_value = output.fields.buffer[head_attribute_index].?;

                                        var next_value: ?BuiltinValue = undefined;

                                        for (inner_body_clause.attributes.sep_items, 0..) |attribute, attribute_index| {
                                            switch (attribute) {
                                                .variable => |variable| {
                                                    if (std.mem.eql(u8, variable.name.term_value.?, reduce.body_property.term_value.?)) {
                                                        next_value = input.fields.buffer[attribute_index];
                                                    }
                                                },
                                                else => {},
                                            }
                                        }

                                        switch (inner_function.args) {
                                            .some => |some_args| {
                                                for (some_args.sep_items, 0..) |arg, arg_index| {
                                                    const name = arg.name.term_value.?;
                                                    switch (arg_index) {
                                                        0 => {
                                                            // TODO - handle case where reduce removes items
                                                            try var_context.variables.append(.{ .name = name, .value = .{ .boolean = true } });
                                                        },
                                                        1 => {
                                                            try var_context.variables.append(.{ .name = name, .value = prev_value });
                                                        },
                                                        2 => {
                                                            try var_context.variables.append(.{ .name = name, .value = next_value.? });
                                                        },
                                                        else => {},
                                                    }
                                                }
                                            },
                                            .none => {},
                                        }

                                        const eval_result = try self.evaluator.evalStatements(namespaced_inner_function.namespace, inner_function.statements, &var_context.variables);
                                        output.fields.buffer[head_attribute_index] = eval_result;

                                        self.evaluator.var_contexts.used -= 1;
                                    }
                                },
                                .value => {
                                    output.fields.buffer[head_attribute_index] = .void;
                                },
                            }
                        }

                        output.active = true;
                        for (head_attributes.sep_items, 0..) |_, head_attribute_index| {
                            if (output.fields.buffer[head_attribute_index]) |_| {} else {
                                output.active = false;
                            }
                        }

                        // We're almost done; just calculate the values dependant on reductions

                        if (output.active) {
                            const var_context = try self.evaluator.var_contexts.create();
                            var_context.variables.reset();

                            for (head_attributes.sep_items, 0..) |head_attribute, head_attribute_index| {

                                // _ = head_attribute_index;
                                switch (head_attribute) {
                                    .body_property => |body_property| {
                                        try var_context.variables.append(
                                            .{ .name = body_property.term_value.?, .value = output.fields.buffer[head_attribute_index].? },
                                        );
                                    },
                                    .reduce => |reduce| {
                                        try var_context.variables.append(
                                            .{ .name = reduce.name.term_value.?, .value = output.fields.buffer[head_attribute_index].? },
                                        );
                                    },
                                    .value => |value| {
                                        const evaluated = try self.evaluator.evalValue(namespaced_rule.namespace, value.value, &var_context.variables);
                                        output.fields.buffer[head_attribute_index] = evaluated;
                                        try var_context.variables.append(
                                            .{ .name = value.name.term_value.?, .value = evaluated },
                                        );
                                    },
                                }
                            }

                            self.evaluator.var_contexts.used -= 1;
                        }
                    }
                }
            }
        } else {
            return error.InputNotMatchingAnyClauses;
        }
    }
}

fn sortFields(invertable_sort_field: InvertableSortField, left: Output, right: Output) bool {
    if (left.fields.used > invertable_sort_field.index and right.fields.used > invertable_sort_field.index) {
        const result = left.fields.buffer[invertable_sort_field.index].?.lessThan(right.fields.buffer[invertable_sort_field.index].?);
        if (invertable_sort_field.invert) {
            return !result;
        } else {
            return result;
        }
    } else {
        return false;
    }
}

fn sortAndPaginate(self: *QueryEngine) !void {

    for (self.sort_fields.slicedBuffer()) |invertable_sort_field| {
        std.mem.sort(Output, self.outputs.slicedBuffer(), invertable_sort_field, sortFields);
    }

    const page_start = self.page.page * self.page.size;
    const page_end = page_start + self.page.size;

    for (self.outputs.slicedBuffer(), 0..) |*output, output_index| {
        if (output_index < page_start or output_index >= page_end) {
            output.active = false;
        }        
    }
}

fn match(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    try self.potentialOutputs(namespaced_rule);

    try self.performJoinsAndAggregations(namespaced_rule);

    try self.sortAndPaginate();
}

pub fn outputsToString(comptime T: type, alloc: std.mem.Allocator, rule_head_name: []const u8, outputs: std.ArrayList(T)) ![]const u8 {
    var buf = std.ArrayList(u8).init(alloc);

    var found = false;

    for (outputs.items) |output| {
        if (output.active) {
            try buf.appendSlice(rule_head_name);
            try buf.appendSlice("(");

            for (output.fields.slicedBuffer(), 0..) |field, index| {
                if (index != 0) {
                    try buf.appendSlice(", ");
                }
                try buf.appendSlice(try field.?.valueToString(alloc));
            }

            try buf.appendSlice(")\n");

            found = true;
        }
    }

    if (!found) {
        return "<empty>\n";
    }

    return buf.items;
}

pub fn compareExpectedOutputs(self: *QueryEngine, alloc: std.mem.Allocator, namespace: Namespace, rule_head_name: []const u8, location: Location) !bool {
    var same = true;

    var cloned_outputs = std.ArrayList(Output).init(alloc);
    for (self.outputs.slicedBuffer()) |*output| {
        if (output.active) {
            try cloned_outputs.append(output.*);
        }
    }

    var cloned_expected_outputs = std.ArrayList(ExpectedOutput).init(alloc);
    try cloned_expected_outputs.appendSlice(self.expected_outputs.slicedBuffer());

    if (cloned_expected_outputs.items.len != cloned_outputs.items.len) {
        same = false;
    } else {
        for (cloned_expected_outputs.items, cloned_outputs.items) |expected_output, output| {
            if (expected_output.fields.used != output.fields.used) {
                same = false;
            } else {
                for (expected_output.fields.slicedBuffer(), output.fields.slicedBuffer()) |expected_field, field| {
                    if (!std.meta.eql(expected_field, field.?.intlikesToInt())) {
                        same = false;
                    }
                }
            }
        }
    }

    if (!same) {
        const actual = try outputsToString(Output, alloc, rule_head_name, cloned_outputs);
        const expected = try outputsToString(ExpectedOutput, alloc, rule_head_name, cloned_expected_outputs);
        try self.reporter.queryTestWrongResult(namespace, actual, expected, location);
    }

    return same;
}

fn calcPrimaryKeysHash(self: *QueryEngine, input_clause: QueryTestClause, namespaced_rule: Preprocessor.Namespaced(rule.Rule), non_reduce: bool) !u64 {
    for (namespaced_rule.value.body.sep_items) |body_clause| {
        if (try self.preprocessor.compareNamespacedIdentifiers(namespaced_rule.namespace, body_clause.namespaced_ident, namespaced_rule.namespace, input_clause.namespaced_ident)) {
            var hasher = std.hash.XxHash3.init(0);

            for (body_clause.attributes.sep_items, input_clause.literal_values.sep_items) |attribute, literal_value| {
                switch (attribute) {
                    .variable => |variable| {
                        if (optToOpt(variable.primary_key)) |_| {
                            if (non_reduce) {
                                const var_name = variable.name.term_value.?;

                                for (namespaced_rule.value.head.attributes.sep_items) |head_attribute| {
                                    switch (head_attribute) {
                                        .body_property => |body_property| {
                                            if (std.mem.eql(u8, var_name, body_property.term_value.?)) {
                                                const value = try Preprocessor.literalExprToBuiltin(literal_value);
                                                hasher.update(&std.mem.toBytes(value.hash()));
                                            }
                                        },
                                        else => {},
                                    }
                                }
                            } else {
                                const value = try Preprocessor.literalExprToBuiltin(literal_value);
                                hasher.update(&std.mem.toBytes(value.hash()));
                            }
                        }
                    },
                    .value => {},
                }
            }

            return hasher.final();
        }
    }

    return error.QueryEngineBodyClauseMismatch;
}

pub fn calcRuleHash(namespaced_rule: Preprocessor.Namespaced(rule.Rule)) u64 {
    return std.hash.XxHash3.hash(namespaced_rule.namespace.hash, namespaced_rule.value.head.name.term_value.?);
}

pub fn runQueryTest(self: *QueryEngine, alloc: std.mem.Allocator, namespace: Namespace, query_test: QueryTest) !bool {
    self.sort_fields.reset();
    self.page = Page.default;

    if (optToOpt(query_test.test_sort)) |test_sort| {
        for (test_sort.sort_by_fields.sep_items) |sort_by_field| {
            var invert = false;

            if (optToOpt(sort_by_field.invert)) |inner_invert| {
                switch (inner_invert) {
                    .value_true => invert = true,
                    else => {},
                }
            }

            const field_index = sort_by_field.sort_by_field;

            try self.sort_fields.append(.{
                .index = try std.fmt.parseInt(usize, field_index.term_value.?, 10),
                .invert = invert,
            });
        }
    }

    if (optToOpt(query_test.test_page)) |test_page| {
        self.page = .{
            .page = try std.fmt.parseInt(usize, test_page.page_index.term_value.?, 10),
            .size = try std.fmt.parseInt(usize, test_page.page_size.term_value.?, 10),
        };
    }

    const namespaced_rule = try self.preprocessor.namespacedIdentifierMatchesDeclaration(rule.Rule, namespace, query_test.expected_output_rule_heads.sep_items[0].namespaced_ident);
    const rule_hash = calcRuleHash(namespaced_rule);

    self.inputs.reset();
    self.expected_outputs.reset();

    for (query_test.input_clauses.sep_items) |input_clause| {
        const clause_hash = Preprocessor.calcNamespacedIdentHash(input_clause.namespaced_ident);
        const primary_keys_hash = try self.calcPrimaryKeysHash(input_clause, namespaced_rule, false);
        const non_reduce_primary_keys_hash = try self.calcPrimaryKeysHash(input_clause, namespaced_rule, true);

        const input = try self.inputs.create();
        input.active = true;
        input.rule_hash = rule_hash;
        input.clause_hash = clause_hash;
        input.fields.reset();
        input.primary_keys_hash = primary_keys_hash;
        input.non_reduce_primary_keys_hash = non_reduce_primary_keys_hash;
        input.part_of_last_scan = false;

        for (input_clause.literal_values.sep_items) |literal_value| {
            try input.fields.append(try Preprocessor.literalExprToBuiltin(literal_value));
        }
    }

    for (query_test.expected_output_rule_heads.sep_items) |rule_head| {
        const expected_output = try self.expected_outputs.create();
        expected_output.location = Preprocessor.namespacedIdLocation(rule_head.namespaced_ident);
        expected_output.fields.reset();
        expected_output.active = true;

        for (rule_head.literal_values.sep_items) |literal_value| {
            try expected_output.fields.append(try Preprocessor.literalExprToBuiltin(literal_value));
        }
    }

    try self.match(namespaced_rule);

    return try self.compareExpectedOutputs(alloc, namespace, namespaced_rule.value.head.name.term_value.?, query_test._5.location);
}

pub fn runQueryTests(self: *QueryEngine, alloc: std.mem.Allocator, imported_items: []const Importer.ImportedItem) !bool {
    var all_tests_succeeded = true;

    for (imported_items) |imported_item| {
        switch (imported_item.item) {
            .test_variant => |test_variant| {
                switch (test_variant) {
                    .query_test => |query_test| {
                        if (!try self.runQueryTest(alloc, imported_item.namespace, query_test)) {
                            all_tests_succeeded = false;
                        }
                    },
                    else => {},
                }
            },
            else => {},
        }
    }

    return all_tests_succeeded;
}

pub fn addInputs(self: *QueryEngine, raw_bytes: []const u8) !void {
    _ = self;
    _ = raw_bytes;
}

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor, evaluator: *Evaluator) !*QueryEngine {
    const matcher = try allocator.create(QueryEngine);

    const inputs = try Inputs.alloc(allocator);
    for (inputs.buffer) |*input| {
        input.fields = try InputFields.alloc(allocator);
    }

    const outputs = try Outputs.alloc(allocator);
    for (outputs.buffer) |*output| {
        output.fields = try OutputFields.alloc(allocator);
    }

    const expected_outputs = try ExpectedOutputs.alloc(allocator);
    for (expected_outputs.buffer) |*expected_output| {
        expected_output.location = Location.zero;
        expected_output.fields = try OutputFields.alloc(allocator);
    }

    matcher.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .evaluator = evaluator,
        .sort_fields = try SortFields.alloc(allocator),
        .page = Page.default,
        .inputs = inputs,
        .outputs = outputs,
        .expected_outputs = expected_outputs,
    };
    return matcher;
}
