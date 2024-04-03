const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinFunctions = @import("./BuiltinFunctions.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Importer = @import("./Importer.zig");
const FnTest = @import("./Syntax/test.zig").FnTest;
const function = @import("./Syntax/function.zig");
const expr = @import("./Syntax/expr.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const Namespace = Preprocessor.Namespace;
const Parser = @import("./Parser.zig");
const optToOpt = Parser.optToOpt;
const Location = @import("./Location.zig");
const Reporter = @import("./Reporter.zig");
const Terminal = Parser.Terminal;
const Token = @import("./Token.zig");
const V = Token.Variant;

const VarContexts = DoubleSlice(VarContext, 1024);
const Variables = DoubleSlice(Variable, 128);
pub const FailedTests = DoubleSlice(FailedTest, 256);
const PrintedFailedTests = DoubleSlice([]const u8, 256);

reporter: *Reporter,
preprocessor: *Preprocessor,
var_contexts: VarContexts,
failed_tests: FailedTests,
printed_failed_tests: PrintedFailedTests,
inside_test: ?Terminal(V.QUOTED_TEXT),

const VarContext = struct {
    variables: Variables,
};

const Variable = struct {
    name: []const u8,
    value: BuiltinValue,
};

pub const FailedTest = struct {
    namespace: Namespace,
    name: Terminal(V.QUOTED_TEXT),
    location: Location,
    expected_value: BuiltinValue,
    actual_value: BuiltinValue,
};

const Evaluator = @This();

pub fn evalValue(self: *Evaluator, namespace: Namespace, value: expr.Value, variables: *Variables) !BuiltinValue {
    switch (value) {
        .not => |not_value| {
            const state = (try self.evalValue(namespace, not_value.value.*, variables)).boolean;
            return .{ .boolean = !state };
        },
        .id_instance => |id_instance| {
            _ = id_instance;
            return error.EvalIdInstanceNotHandled;
        },
        .prop_or_call => |prop_or_call| {
            const items = prop_or_call.property.sep_items;

            if (items.len > 2) {
                return error.EvalPropOrCallTooManyItems;
            } else {
                if (optToOpt(prop_or_call.call_w_braces)) |call_w_braces| {
                    var function_called_with: []const expr.Value = &.{};

                    if (optToOpt(call_w_braces.call)) |args| {
                        function_called_with = args.sep_items;
                    }

                    if (items.len == 2 and std.mem.eql(u8, items[0].term_value.?, "bi")) {
                        if (self.preprocessor.builtin_functions.functionWithName(items[1].term_value.?)) |builtin_function| {
                            var builtin_args: [BuiltinFunctions.max_args]BuiltinValue = undefined;

                            for (function_called_with, 0..) |called_with, index| {
                                builtin_args[index] = try self.evalValue(namespace, called_with, variables);
                            }

                            const call_context = .{
                                .args = builtin_args,
                                .failed_tests = &self.failed_tests,
                                .reporter = self.reporter,

                                .inside_test = self.inside_test,
                                .namespace = namespace,
                                .location = Preprocessor.calcValueLocation(value),
                            };

                            return builtin_function.call(call_context);
                        } else {
                            return error.EvalNonExistentBuiltinFunction;
                        }
                    } else {
                        var decl_within_namespace = items[0];
                        var inner_namespace = namespace;

                        if (items.len == 2) {
                            decl_within_namespace = items[1];

                            var found_import = false;
                            for (self.preprocessor.imports.items) |inner_import| {
                                if (std.mem.eql(u8, items[0].term_value.?, inner_import.value.name.term_value.?)) {
                                    inner_namespace = inner_import.import_namespace;
                                    found_import = true;
                                    break;
                                }
                            }
                            if (!found_import) {
                                std.debug.print("Eval Failed - could not find import namespace '{s}'\n", .{items[0].term_value.?});
                                return error.EvalFailedToFindImportNamespace;
                            }
                        }

                        for (self.preprocessor.declarations.items) |declaration| {
                            switch (declaration.variant) {
                                .function => |inner_function| {
                                    if (std.mem.eql(u8, inner_function.name.term_value.?, decl_within_namespace.term_value.?)) {
                                        var new_context = try self.var_contexts.create();
                                        new_context.variables.reset();

                                        if (optToOpt(inner_function.args)) |inner_function_args| {
                                            for (function_called_with, inner_function_args.sep_items) |called_with, function_arg| {
                                                try new_context.variables.append(.{
                                                    .name = function_arg.name.term_value.?,
                                                    .value = try self.evalValue(namespace, called_with, variables),
                                                });

                                                if (try self.evalStatements(namespace, inner_function.statements, &new_context.variables)) |returned| {
                                                    return returned;
                                                }
                                                return .void;
                                            }
                                        }
                                    }
                                },
                                else => {},
                            }
                        }

                        return error.EvalFunctionNameNotFound;
                    }
                } else {
                    if (items.len == 1) {
                        const var_name = items[0].term_value.?;
                        for (variables.slicedBuffer()) |variable| {
                            if (std.mem.eql(u8, variable.name, var_name)) {
                                return variable.value;
                            }
                        }

                        std.debug.print("Eval Failed - Undefined Variable: {s}", .{var_name});
                        return error.EvalInvalidVariable;
                    } else {
                        // validate dot property
                        return error.EvalDotPropertyNotImplemented;
                    }
                }
            }
        },
        .literal => |literal| {
            switch (literal) {
                .string => |string| {
                    return .{ .string = Preprocessor.copyIntoBuiltinString(string.term_value.?) };
                },
                .int => |int| {
                    return .{ .int = try std.fmt.parseInt(i64, int.term_value.?, 10) };
                },
                .float => |float| {
                    return .{ .float = try std.fmt.parseFloat(f64, float.term_value.?) };
                },
                .boolean => |boolean| {
                    switch (boolean) {
                        .value_false => return .{ .boolean = false },
                        .value_true => return .{ .boolean = true },
                    }
                },
            }
        },
        .math_op => |math_op| {
            const left_value = outer: {
                switch (math_op.anti_loop_inner.left) {
                    .braces => |braces| break :outer braces.value,
                    .no_braces => |no_braces| break :outer no_braces,
                }
            };
            const right_value = outer: {
                switch (math_op.anti_loop_inner.right) {
                    .braces => |braces| break :outer braces.value,
                    .no_braces => |no_braces| break :outer no_braces,
                }
            };

            const left = try self.evalValue(namespace, left_value, variables);
            const right = try self.evalValue(namespace, right_value, variables);

            switch (math_op.anti_loop_inner.op) {
                .double_equals => switch (left) {
                    .boolean => |v| return .{ .boolean = v == right.boolean },
                    .session => |v| return .{ .boolean = v == right.session },
                    .id => |v| return .{ .boolean = v == right.id },
                    .string => |v| return .{ .boolean = std.mem.eql(u8, &v, &right.string) },
                    .int => |v| return .{ .boolean = v == right.int },
                    .float => |v| return .{ .boolean = v == right.float },
                    .void => return .{ .boolean = true },
                    .html => |v| return .{ .boolean = v == right.html },
                },
                .not_equals => switch (left) {
                    .boolean => |v| return .{ .boolean = v != right.boolean },
                    .session => |v| return .{ .boolean = v != right.session },
                    .id => |v| return .{ .boolean = v != right.id },
                    .string => |v| return .{ .boolean = !std.mem.eql(u8, &v, &right.string) },
                    .int => |v| return .{ .boolean = v != right.int },
                    .float => |v| return .{ .boolean = v != right.float },
                    .void => return .{ .boolean = false },
                    .html => |v| return .{ .boolean = v != right.html },
                },
                .less_than => switch (left) {
                    .float => |v| return .{ .boolean = v < right.float },
                    .int => |v| return .{ .boolean = v < right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .less_than_or_eq => switch (left) {
                    .float => |v| return .{ .boolean = v <= right.float },
                    .int => |v| return .{ .boolean = v <= right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .greater_than => switch (left) {
                    .float => |v| return .{ .boolean = v > right.float },
                    .int => |v| return .{ .boolean = v > right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .greater_than_or_eq => switch (left) {
                    .float => |v| return .{ .boolean = v >= right.float },
                    .int => |v| return .{ .boolean = v >= right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .divide => switch (left) {
                    .float => |v| return .{ .float = v / right.float },
                    .int => |v| return .{ .int = @divExact(v, right.int) },
                    else => return error.EvalInvalidMathOp,
                },
                .multiply => switch (left) {
                    .float => |v| return .{ .float = v * right.float },
                    .int => |v| return .{ .int = v * right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .add => switch (left) {
                    .float => |v| return .{ .float = v + right.float },
                    .int => |v| return .{ .int = v + right.int },
                    .string => |v| {
                        var new_str: Preprocessor.BuiltinString = undefined;
                        const left_str = v[0..Preprocessor.builtinStringLen(v)];
                        const right_str = right.string[0..Preprocessor.builtinStringLen(right.string)];
                        const result = std.fmt.bufPrint(&new_str, "{s}{s}", .{left_str, right_str}) catch {
                            std.debug.print("strings are too long to concat: '{s}' and '{s}' - their combined length is {} while the max length is {}\n",
                                .{v, right.string, v.len + right.string.len, new_str.len});
                            return .{ .string = Preprocessor.emptyBuiltinString() };
                        };
                        return .{ .string = Preprocessor.copyIntoBuiltinString(result) };
                    },
                    else => return error.EvalInvalidMathOp,
                },
                .subtract => switch (left) {
                    .float => |v| return .{ .float = v - right.float },
                    .int => |v| return .{ .int = v - right.int },
                    else => return error.EvalInvalidMathOp,
                },
                .modulus => switch (left) {
                    .float => |v| return .{ .float = @mod(v, right.float) },
                    .int => |v| return .{ .int = @mod(v, right.int) },
                    else => return error.EvalInvalidMathOp,
                },
            }
        },
    }
}

const EvalErrors = error{
    Overflow,
    DoubleSliceOutOfMemory,
    EvalIdInstanceNotHandled,
    EvalPropOrCallTooManyItems,
    EvalFailedToFindImportNamespace,
    EvalFunctionNameNotFound,
    EvalInvalidVariable,
    EvalDotPropertyNotImplemented,
    InvalidCharacter,
    EvalInvalidMathOp,
    EvalNonExistentBuiltinFunction,
};

pub fn evalStatements(self: *Evaluator, namespace: Namespace, statements: []const function.Statement, variables: *Variables) EvalErrors!?BuiltinValue {
    for (statements) |statement| {
        switch (statement) {
            .if_statement => |if_statement| {
                if ((try self.evalValue(namespace, if_statement.body.value, variables)).boolean) {
                    if (try self.evalStatements(namespace, if_statement.body.inner_statements, variables)) |value| {
                        return value;
                    }
                } else {
                    var found_truthy_item = false;

                    for (if_statement.if_else_statements) |if_else_statement| {
                        if ((try self.evalValue(namespace, if_else_statement.body.value, variables)).boolean) {
                            if (try self.evalStatements(namespace, if_else_statement.body.inner_statements, variables)) |value| {
                                return value;
                            }
                            found_truthy_item = true;
                            break;
                        }
                    }

                    if (!found_truthy_item) {
                        if (optToOpt(if_statement.else_statement)) |else_statement| {
                            if (try self.evalStatements(namespace, else_statement.inner_statements, variables)) |value| {
                                return value;
                            }
                        }
                    }
                }
            },
            .return_statement => |return_statement| {
                if (optToOpt(return_statement.value)) |value| {
                    return try self.evalValue(namespace, value, variables);
                } else {
                    return .void;
                }
            },
            .var_init_statement => |var_init_statement| {
                try variables.append(.{
                    .name = var_init_statement.name.term_value.?,
                    .value = try self.evalValue(namespace, var_init_statement.value, variables),
                });
            },
            .value_statement => |value_statement| {
                _ = try self.evalValue(namespace, value_statement.value, variables);
            },
            .var_assign_statement => |var_assign_statement| {
                for (variables.slicedBuffer()) |*variable| {
                    if (std.mem.eql(u8, variable.name, var_assign_statement.name.term_value.?)) {
                        variable.value = try self.evalValue(namespace, var_assign_statement.value, variables);
                        break;
                    }
                }
            },
        }
    }

    return null;
}

pub fn runFunctionTest(self: *Evaluator, namespace: Namespace, fn_test: FnTest) !void {
    self.var_contexts.reset();
    var new_context = try self.var_contexts.create();
    new_context.variables.reset();
    self.inside_test = fn_test.name;
    _ = try self.evalStatements(namespace, fn_test.statements, &new_context.variables);
    self.inside_test = null;
}

pub fn runFunctionTests(self: *Evaluator, imported_items: []const Importer.ImportedItem) !bool {
    for (imported_items) |imported_item| {
        switch (imported_item.item) {
            .test_variant => |test_variant| {
                switch (test_variant) {
                    .fn_test => |fn_test| {
                        try self.runFunctionTest(imported_item.namespace, fn_test);
                    },
                    else => {},
                }
            },
            else => {},
        }
    }

    var failures_exist = false;

    for (self.failed_tests.slicedBuffer()) |failed_test| {

        var already_printed = false;
        for (self.printed_failed_tests.slicedBuffer()) |printed_failed_test| {
            if (std.mem.eql(u8, failed_test.name.term_value.?, printed_failed_test)) {
                already_printed = true;
                break;
            }
        }

        if (!already_printed) {
            try self.reporter.testFailedName(failed_test.namespace, failed_test.name);
        }

        try self.printed_failed_tests.append(failed_test.name.term_value.?);
        
        const actual_str = try failed_test.actual_value.valueToString(self.reporter.allocator);
        const expected_str = try failed_test.expected_value.valueToString(self.reporter.allocator);
        try self.reporter.testFailedExpect(failed_test.namespace, failed_test.location, actual_str, expected_str);
        failures_exist = true;
    }

    return !failures_exist;
}

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor) !*Evaluator {
    const evaluator = try allocator.create(Evaluator);

    const var_contexts = try VarContexts.alloc(allocator);
    for (var_contexts.buffer) |*var_context| {
        var_context.variables = try Variables.alloc(allocator);
    }

    const failed_tests = try FailedTests.alloc(allocator);
    const printed_failed_tests = try PrintedFailedTests.alloc(allocator);

    evaluator.* = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .var_contexts = var_contexts,
        .failed_tests = failed_tests,
        .printed_failed_tests = printed_failed_tests,
        .inside_test = null,
    };
    return evaluator;
}
