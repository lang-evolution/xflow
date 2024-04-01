const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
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
