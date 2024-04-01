const std = @import("std");

const BuiltinFunctions = @This();

const BuiltinFunction = struct {};

pub fn registerFunction() void {}

pub fn functionWithName(self: *BuiltinFunctions, function: []const u8) ?BuiltinFunction {
    _ = function;
    _ = self;
    return null;
}

pub fn init(allocator: std.mem.Allocator) !*BuiltinFunctions {
    const builtin_functions = try allocator.create(BuiltinFunctions);
    builtin_functions.* = .{};
    return builtin_functions;
}
