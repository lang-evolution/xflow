const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");

registered_functions: []const BuiltinFunction,

const BuiltinFunctions = @This();

const BuiltinFunction = struct {
    name: []const u8,
    arg_tys: []const Preprocessor.BuiltinValueType,
    return_ty: Preprocessor.BuiltinValueType,
    call: *const fn () void,
};

pub fn functionWithName(self: *BuiltinFunctions, function: []const u8) ?BuiltinFunction {
    for (self.registered_functions) |builtin_function| {
        if (std.mem.eql(u8, builtin_function.name, function)) {
            return builtin_function;
        }
    }

    return null;
}

fn builtinNoop() void {}

pub fn init(allocator: std.mem.Allocator) !*BuiltinFunctions {
    const builtin_functions = try allocator.create(BuiltinFunctions);
    builtin_functions.* = .{
        .registered_functions = &.{
            .{ .name = "print", .arg_tys = &.{ .string }, .return_ty = .void, .call = builtinNoop },
        },
    };
    return builtin_functions;
}
