const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const Evaluator = @import("./Evaluator.zig");
const BuiltinValue = Preprocessor.BuiltinValue;
const BuiltinValueType = Preprocessor.BuiltinValueType;
const FailedTests = Evaluator.FailedTests;
const Reporter = @import("./Reporter.zig");
const Location = @import("./Location.zig");
const Namespace = Preprocessor.Namespace;
const Parser = @import("./Parser.zig");
const Terminal = Parser.Terminal;
const Token = @import("./Token.zig");
const V = Token.Variant;

registered_functions: []const BuiltinFunction,

pub const max_args = 32;

const BuiltinFunctions = @This();

const BuiltinFunction = struct {
    name: []const u8,
    arg_tys: []const BuiltinValueType,
    return_ty: BuiltinValueType,
    call: *const fn (context: CallContext) BuiltinValue,
    expect: bool = false,
};

pub const CallContext = struct {
    args: [max_args]BuiltinValue,
    failed_tests: *FailedTests,
    reporter: *Reporter,

    inside_test: ?Terminal(V.QUOTED_TEXT),
    namespace: Namespace,
    location: Location,
};

pub fn functionWithName(self: *BuiltinFunctions, function: []const u8) ?BuiltinFunction {
    for (self.registered_functions) |builtin_function| {
        if (std.mem.eql(u8, builtin_function.name, function)) {
            return builtin_function;
        }
    }

    return null;
}

fn builtinPrint(context: CallContext) BuiltinValue {
    std.debug.print("{s}", .{context.args[0].string});
    return .void;
}

fn builtinPrintLn(context: CallContext) BuiltinValue {
    std.debug.print("{s}\n", .{context.args[0].string});
    return .void;
}

fn builtinExpect(context: CallContext) BuiltinValue {
    if (!std.meta.eql(context.args[0], context.args[1])) {
        if (context.inside_test) |inside_test| {
            context.failed_tests.append(.{
                .name = inside_test,
                .actual_value = context.args[0],
                .expected_value = context.args[1],
                .location = context.location,
                .namespace = context.namespace,
            }) catch {};
        }
    }
    return .void;
}

fn builtinInvalidSession(context: CallContext) BuiltinValue {
    _ = context;
    return .{ .session = 0 };
}

pub fn init(allocator: std.mem.Allocator) !*BuiltinFunctions {
    const builtin_functions = try allocator.create(BuiltinFunctions);
    builtin_functions.* = .{
        .registered_functions = &.{
            .{ .name = "print", .arg_tys = &.{.string}, .return_ty = .void, .call = builtinPrint },
            .{ .name = "printLn", .arg_tys = &.{.string}, .return_ty = .void, .call = builtinPrintLn },
            .{ .name = "intExpect", .arg_tys = &.{ .int, .int }, .return_ty = .void, .call = builtinExpect, .expect = true },
            .{ .name = "floatExpect", .arg_tys = &.{ .float, .float }, .return_ty = .void, .call = builtinExpect, .expect = true },
            .{ .name = "boolExpect", .arg_tys = &.{ .boolean, .boolean }, .return_ty = .void, .call = builtinExpect, .expect = true },
            .{ .name = "stringExpect", .arg_tys = &.{ .string, .string }, .return_ty = .void, .call = builtinExpect, .expect = true },
            .{ .name = "invalidSession", .arg_tys = &.{}, .return_ty = .session, .call = builtinInvalidSession },
        },
    };
    return builtin_functions;
}
