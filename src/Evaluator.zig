const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Importer = @import("./Importer.zig");
const FnTest = @import("./Syntax/test.zig").FnTest;
const function = @import("./Syntax/function.zig");
const expr = @import("./Syntax/expr.zig");
const BuiltinValue = Preprocessor.BuiltinValue;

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

pub fn evalValue(self: *Evaluator, value: expr.Value, var_context: *VarContext) !BuiltinValue {
    _ = self;
    _ = var_context;
    _ = value;

    return .void;
}

pub fn evalStatement(self: *Evaluator, statement: function.Statement, var_context: *VarContext) !?BuiltinValue {
    switch(statement) {
        .if_statement => |if_statement| {
            if ((try self.evalValue(if_statement.body.value, var_context)).boolean) {
                // return 
            }
        },
        .return_statement => |return_statement| {
            _  = return_statement;
            // return try self.evalValue(return_statement.value, var_context);
        },
        else => {},
    }

    return null;
}

pub fn runFunctionTest(self: *Evaluator, fn_test: FnTest) !void {
    var empty_context = try self.var_contexts.create();
    empty_context.variables.reset();
    for (fn_test.statements) |statement| {
        if (try self.evalStatement(statement, empty_context)) |_| {
            break;
        }
    }
}

pub fn runFunctionTests(self: *Evaluator, imported_items: []const Importer.ImportedItem) !void {
    for (imported_items) |imported_item| {
        switch(imported_item.item) {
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
