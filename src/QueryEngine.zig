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
const Token = @import("./Token.zig");
const Location = @import("./Location.zig");
const pretty = @import("pretty");
const V = Token.Variant;
const Terminal = Parser.Terminal;
const optToOpt = Parser.optToOpt;
const copyIntoBuiltinString = Preprocessor.copyIntoBuiltinString;

const max_reducers = 32;
// const max_inputs = 1024 * 32;
// const max_outputs = 1024 * 32;
const max_inputs = 1024 * 2;
const max_outputs = 1024 * 2;
const max_expected_outputs = 128;

const QueryEngine = @This();

const ReducerBindings = DoubleSlice(BuiltinValue, max_reducers);
const SortFields = DoubleSlice(InvertableSortField, max_fields);
const Inputs = DoubleSlice(Input, max_inputs);
const Outputs = DoubleSlice(Output, max_outputs);
const InputFields = DoubleSlice(BuiltinValue, max_fields);
const OutputFields = DoubleSlice(BuiltinValue, max_fields);
const ExpectedOutputs = DoubleSlice(ExpectedOutput, max_expected_outputs);
const ExistingPrimaryKeys = DoubleSlice(u64, max_inputs);

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,
reducer_bindings: ReducerBindings,
sort_fields: SortFields,
page: Page,
inputs: Inputs,
outputs: Outputs,
expected_outputs: ExpectedOutputs,
existing_primary_keys: ExistingPrimaryKeys,

pub const PrimaryKeyValue = struct {
    key_hash: u64,
    values_hash: u64,
};

pub const BodyPropertyBinding = struct {
    matched: bool,
    fixed: bool,
    value: ?BuiltinValue = null,
};

pub const Binding = union {
    value: ReducerBindings,
    body_propery: BodyPropertyBinding,
};

pub const Input = struct {
    clause_hash: u64,
    primary_keys_hash: u64,
    active: bool,
    part_of_last_scan: bool,
    fields: InputFields,
};

pub const Output = struct {
    fields: OutputFields,
};

pub const ExpectedOutput = struct {
    location: Location,
    fields: OutputFields,
};

pub const InvertableSortField = struct {
    sort_field: SortField,
    invert: bool,
};

pub const SortField = union {
    field_name: BuiltinString,
    field_index: usize,
};

pub const Page = struct {
    page: usize,
    size: usize,

    pub const default = .{
        .page = 0,
        .size = std.math.maxInt(usize),
    };
};

fn scanPrimaryKeys(self: *QueryEngine) !void {
    self.existing_primary_keys.reset();

    var index = self.inputs.used;

    while (index > 0) {
        index -= 1;

        var input = &self.inputs.buffer[index];

        if (input.active) {
            var found_existing_key = false;

            for (self.existing_primary_keys.slicedBuffer()) |existing_primary_key| {
                if (input.primary_keys_hash == existing_primary_key) {
                    found_existing_key = true;
                    break;
                }
            }

            if (found_existing_key) {
                input.active = false;
            } else {
                try self.existing_primary_keys.append(input.primary_keys_hash);
            }
        }
    }
}

fn discardMismatchingInputs(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    for (self.inputs.slicedBuffer()) |*input| {
        if (!input.active) {
            continue;
        }

        var found_body_clause = false;

        outer: for (namespaced_rule.value.body.sep_items) |body_clause| {
            const clause_hash = Preprocessor.calcNamespacedIdentHash(body_clause.namespaced_ident);
            if (clause_hash == input.clause_hash) {
                found_body_clause = true;

                for (body_clause.attributes.sep_items, input.fields.slicedBuffer()) |attribute, field| {
                    switch (attribute) {
                        .value => |value| {
                            self.evaluator.var_contexts.reset();
                            var new_context = try self.evaluator.var_contexts.create();
                            new_context.variables.reset();

                            const evaled_value = try self.evaluator.evalValue(namespaced_rule.namespace, value, &new_context.variables);

                            if (!std.meta.eql(evaled_value, field)) {
                                found_body_clause = false;
                                continue :outer;
                            }
                        },
                        else => {},
                    }
                }
            }
        }

        if (!found_body_clause) {
            input.active = false;
        }
    }
}

fn performJoins(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    for (namespaced_rule.value.head.attributes.sep_items) |head_attribute| {
        _ = head_attribute;        
    }

    for (self.inputs.slicedBuffer()) |input| {
        if (input.active) {
            for (self.inputs.slicedBuffer()) |inner_input| {
                if (inner_input.active) {
                    try pretty.print(std.heap.page_allocator, inner_input, .{ .array_max_len =  5 });
                    
                }
            }
        }
    }
}

fn calcVars(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    _ = self;
    _ = namespaced_rule;
}

fn match(self: *QueryEngine, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !void {
    self.reducer_bindings.reset();
    self.outputs.reset();

    try self.discardMismatchingInputs(namespaced_rule);
    try self.scanPrimaryKeys();
    try self.performJoins(namespaced_rule);
    try self.calcVars(namespaced_rule);
}

pub fn outputsToString(alloc: std.mem.Allocator, rule_head_name: []const u8, outputs: anytype) ![]const u8 {
    if (outputs.used == 0) {
        return "<empty>\n";
    } else {
        var buf = std.ArrayList(u8).init(alloc);

        for (outputs.slicedBuffer()) |output| {
            try buf.appendSlice(rule_head_name);
            try buf.appendSlice("(");

            for (output.fields.slicedBuffer(), 0..) |field, index| {
                if (index != 0) {
                    try buf.appendSlice(", ");
                }
                try buf.appendSlice(try field.valueToString(alloc));
            }

            try buf.appendSlice(")\n");
        }

        return buf.items;
    }
}

pub fn compareExpectedOutputs(self: *QueryEngine, alloc: std.mem.Allocator, namespace: Namespace, rule_head_name: []const u8, location: Location) !bool {
    var same = true;

    if (self.expected_outputs.used != self.outputs.used) {
        same = false;
    } else {
        for (self.expected_outputs.slicedBuffer(), self.outputs.slicedBuffer()) |expected_output, output| {
            if (expected_output.fields.used != output.fields.used) {
                same = false;
            } else {
                for (expected_output.fields.slicedBuffer(), output.fields.slicedBuffer()) |expected_field, field| {
                    if (!std.meta.eql(expected_field, field.intlikesToInt())) {
                        same = false;
                    }
                }
            }
        }
    }

    if (!same) {
        const actual = try outputsToString(alloc, rule_head_name, self.outputs);
        const expected = try outputsToString(alloc, rule_head_name, self.expected_outputs);
        try self.reporter.queryTestWrongResult(namespace, actual, expected, location);
    }

    return same;
}

fn calcPrimaryKeysHash(self: *QueryEngine, input_clause: QueryTestClause, namespaced_rule: Preprocessor.Namespaced(rule.Rule)) !u64 {
    for (namespaced_rule.value.body.sep_items) |body_clause| {
        if (try self.preprocessor.compareNamespacedIdentifiers(namespaced_rule.namespace, body_clause.namespaced_ident, namespaced_rule.namespace, input_clause.namespaced_ident)) {
            var hasher = std.hash.XxHash3.init(0);

            for (body_clause.attributes.sep_items, input_clause.literal_values.sep_items) |attribute, literal_value| {
                switch (attribute) {
                    .variable => |variable| {
                        if (optToOpt(variable.primary_key)) |_| {
                            hasher.update(&std.mem.toBytes(try Preprocessor.literalExprToBuiltin(literal_value)));
                        }
                    },
                    else => {},
                }
            }

            return hasher.final();
        }
    }

    return error.QueryEngineBodyClauseMismatch;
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

            switch (sort_by_field.sort_by_field) {
                .field_name => |field_name| try self.sort_fields.append(.{
                    .sort_field = .{ .field_name = copyIntoBuiltinString(field_name.term_value.?) },
                    .invert = invert,
                }),
                .field_index => |field_index| try self.sort_fields.append(.{
                    .sort_field = .{ .field_index = try std.fmt.parseInt(usize, field_index.term_value.?, 10) },
                    .invert = invert,
                }),
            }
        }
    }

    if (optToOpt(query_test.test_page)) |test_page| {
        self.page = .{
            .page = try std.fmt.parseInt(usize, test_page.page_index.term_value.?, 10),
            .size = try std.fmt.parseInt(usize, test_page.page_size.term_value.?, 10),
        };
    }

    const namespaced_rule = try self.preprocessor.namespacedIdentifierMatchesDeclaration(rule.Rule, namespace, query_test.expected_output_rule_heads.sep_items[0].namespaced_ident);

    self.inputs.reset();
    self.expected_outputs.reset();

    for (query_test.input_clauses.sep_items) |input_clause| {
        const clause_hash = Preprocessor.calcNamespacedIdentHash(input_clause.namespaced_ident);
        const primary_keys_hash = try self.calcPrimaryKeysHash(input_clause, namespaced_rule);

        const input = try self.inputs.create();
        input.active = true;
        input.clause_hash = clause_hash;
        input.fields.reset();
        input.primary_keys_hash = primary_keys_hash;
        input.part_of_last_scan = false;

        for (input_clause.literal_values.sep_items) |literal_value| {
            try input.fields.append(try Preprocessor.literalExprToBuiltin(literal_value));
        }
    }

    for (query_test.expected_output_rule_heads.sep_items) |rule_head| {
        const expected_output = try self.expected_outputs.create();
        expected_output.location = Preprocessor.namespacedIdLocation(rule_head.namespaced_ident);
        expected_output.fields.reset();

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
        .reducer_bindings = try ReducerBindings.alloc(allocator),
        .sort_fields = try SortFields.alloc(allocator),
        .page = Page.default,
        .inputs = inputs,
        .outputs = outputs,
        .expected_outputs = expected_outputs,
        .existing_primary_keys = try ExistingPrimaryKeys.alloc(allocator),
    };
    return matcher;
}

// test "Fixed Body Field" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     // to rerun the test when the source changes
//     _ = @embedFile("parser_examples/query_engine.xfl");

//     const main_import_path = "src/parser_examples/query_engine.xfl";
//     var importer = Importer.init(alloc);

//     _ = try importer.import(main_import_path);

//     const reporter = try Reporter.init(alloc);
//     const migrator = try Migrator.init(alloc);
//     const preprocessor = try Preprocessor.init(alloc, importer.imported_items, reporter, migrator);
//     const evaluator = try Evaluator.init(alloc, reporter, preprocessor);

//     const query_engine = try QueryEngine.init(alloc, reporter, preprocessor, evaluator);
//     const tests_succeeded = try query_engine.runQueryTests(alloc, importer.imported_items.items);

//     try testing.expect(tests_succeeded);
// }
