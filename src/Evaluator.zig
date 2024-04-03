const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Importer = @import("./Importer.zig");
const FnTest = @import("./Syntax/test.zig").FnTest;
const function = @import("./Syntax/function.zig");
const expr = @import("./Syntax/expr.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const Parser = @import("./Parser.zig");
const optToOpt = Parser.optToOpt;

const VarContexts = DoubleSlice(VarContext, 1024);
const Variables = DoubleSlice(Variable, 128);

var_contexts: VarContexts,

const VarContext = struct {
    variables: Variables,
};

const Variable = struct {
    name: []const u8,
    value: BuiltinValue,
};

const Evaluator = @This();

pub fn evalValue(self: *Evaluator, value: expr.Value, variables: *Variables) !BuiltinValue {
    _ = self;
    _ = value;
    _ = variables;

    return .void;
}

pub fn evalStatements(self: *Evaluator, statements: []const function.Statement, variables: *Variables) !?BuiltinValue {
    for (statements) |statement| {
        switch (statement) {
            .if_statement => |if_statement| {
                if ((try self.evalValue(if_statement.body.value, variables)).boolean) {
                    if (try self.evalStatements(if_statement.body.inner_statements, variables)) |value| {
                        return value;
                    }
                } else {
                    var found_truthy_item = false;

                    for (if_statement.if_else_statements) |if_else_statement| {
                        if ((try self.evalValue(if_else_statement.body.value, variables)).boolean) {
                            if (try self.evalStatements(if_else_statement.body.inner_statements, variables)) |value| {
                                return value;
                            }
                            found_truthy_item = true;
                            break;
                        }
                    }

                    if (!found_truthy_item) {
                        if (optToOpt(if_statement.else_statement)) |else_statement| {
                            if (try self.evalStatements(else_statement.inner_statements, variables)) |value| {
                                return value;
                            }
                        }
                    }
                }
            },
            .return_statement => |return_statement| {
                if (optToOpt(return_statement.value)) |value| {
                    return try self.evalValue(value, variables);
                } else {
                    return .void;
                }
            },
            .var_init_statement => |var_init_statement| {
                try variables.append(.{
                    .name = var_init_statement.name.term_value.?,
                    .value = try self.evalValue(var_init_statement.value, variables),
                });
            },
            .value_statement => |value_statement| {
                _ = try self.evalValue(value_statement.value, variables);
            },
            .var_assign_statement => |var_assign_statement| {
                for (variables.slicedBuffer()) |*variable| {
                    if (std.mem.eql(u8, variable.name, var_assign_statement.name.term_value.?)) {
                        variable.value = try self.evalValue(var_assign_statement.value, variables);
                    }
                }
            },
        }
    }

    return null;
}

pub fn runFunctionTest(self: *Evaluator, fn_test: FnTest) !void {
    self.var_contexts.reset();
    var new_context = try self.var_contexts.create();
    new_context.variables.reset();
    _ = try self.evalStatements(fn_test.statements, &new_context.variables);
}

pub fn runFunctionTests(self: *Evaluator, imported_items: []const Importer.ImportedItem) !void {
    for (imported_items) |imported_item| {
        switch (imported_item.item) {
            .test_variant => |test_variant| {
                switch (test_variant) {
                    .fn_test => |fn_test| {
                        try self.runFunctionTest(fn_test);
                    },
                    else => {},
                }
            },
            else => {},
        }
    }
}

pub fn init(allocator: std.mem.Allocator) !*Evaluator {
    const evaluator = try allocator.create(Evaluator);

    const var_contexts = try VarContexts.alloc(allocator);
    for (var_contexts.buffer) |*var_context| {
        var_context.variables = try Variables.alloc(allocator);
    }

    evaluator.* = .{
        .var_contexts = var_contexts,
    };
    return evaluator;
}
