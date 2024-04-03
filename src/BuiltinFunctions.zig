const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinValueType = Preprocessor.BuiltinValueType;

registered_functions: []const BuiltinFunction,

pub const max_args = 32;

const BuiltinFunctions = @This();

const BuiltinFunction = struct {
    name: []const u8,
    arg_tys: []const BuiltinValueType,
    return_ty: BuiltinValueType,
    call: *const fn (args: [max_args]BuiltinValue) BuiltinValue,
};

pub fn functionWithName(self: *BuiltinFunctions, function: []const u8) ?BuiltinFunction {
    for (self.registered_functions) |builtin_function| {
        if (std.mem.eql(u8, builtin_function.name, function)) {
            return builtin_function;
        }
    }

    return null;
}

fn builtinPrint(args: [max_args]BuiltinValue) BuiltinValue {
    std.debug.print("{s}", .{args[0].string});
    return .void;
}

fn builtinPrintLn(args: [max_args]BuiltinValue) BuiltinValue {
    std.debug.print("{s}\n", .{args[0].string});
    return .void;
}

pub fn init(allocator: std.mem.Allocator) !*BuiltinFunctions {
    const builtin_functions = try allocator.create(BuiltinFunctions);
    builtin_functions.* = .{
        .registered_functions = &.{
            .{ .name = "print", .arg_tys = &.{ .string }, .return_ty = .void, .call = builtinPrint },
            .{ .name = "printLn", .arg_tys = &.{ .string }, .return_ty = .void, .call = builtinPrintLn },
        },
    };
    return builtin_functions;
}
