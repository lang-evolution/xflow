const std = @import("std");
const testing = std.testing;
const Parser = @import("./Parser.zig");
const Output = Parser.Output;
const LOC = Parser.LOC;
const Location = @import("./Location.zig");
const Flattener = @import("./Flattener.zig");

allocator: std.mem.Allocator,
terminals_with_depths: std.ArrayList(Flattener.TerminalWithDepth),

const StructGen = @This();

fn structGenInner(self: *StructGen, comptime T: type) !T {
    const U = @typeInfo(T).Struct.fields[0].type;

    if (U == []const u8) {
        return .{ .value = self.terminals_with_depths.pop()[0], .location = Location.zero };
    } else {
        switch (@typeInfo(U)) {
            .Struct => |str| {
                var result_value: U = undefined;
                inline for (str.fields) |field| {
                    @field(result_value, field.name) = try self.structGenInner(field.type);
                }

                const result = LOC(U){ .value = result_value, .location = Location.zero };
                return result;
            },
            .Pointer => |pointer| {
                @compileLog(pointer);
            },
            else => {},
        }
    }

    return error.A;
}

pub fn structGen(comptime T: type, allocator: std.mem.Allocator, output: Output) !T {
    const terminals_with_depths = try Flattener.flattenOutput(allocator, output);
    Flattener.printFlattenedOutput(terminals_with_depths);
    std.mem.reverse(Flattener.TerminalWithDepth, terminals_with_depths.items);

    var struct_gen = StructGen{ .allocator = allocator, .terminals_with_depths = terminals_with_depths };
    return try struct_gen.structGenInner(T);
}
