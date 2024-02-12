const std = @import("std");
const testing = std.testing;
const Parser = @import("./Parser.zig");
const Output = Parser.Output;
const LOC = Parser.LOC;
const Location = @import("./Location.zig");
const Flattener = @import("./Flattener.zig");

allocator: std.mem.Allocator,
terminals_with_depths: std.ArrayList(Flattener.TerminalWithNonTerminals),

// If the difference in depth changes
// equal or more than this we move to the next field
const DEPTH_SKIP_TRIGGER = 2;

const StructGen = @This();

fn shouldSkip(self: *StructGen) bool {
    const len = self.terminals_with_depths.items.len;
    if (len >= 2) {
        const new_depth: isize = @intCast(self.terminals_with_depths.items[len - 2][1]);
        const prev_depth: isize = @intCast(self.terminals_with_depths.items[len - 1][1]);
        const diff = @abs(prev_depth - new_depth);
        std.debug.print("\nnew={} prev={} diff={}\n", .{ new_depth, prev_depth, diff });
        return diff >= DEPTH_SKIP_TRIGGER;
    } else {
        return false;
    }
}

fn structGenInner(self: *StructGen, comptime T: type) !T {
    const U = @typeInfo(T).Struct.fields[0].type;

    if (U == []const u8) {
        if (self.terminals_with_depths.popOrNull()) |terminal_with_depth| {
            return .{ .value = terminal_with_depth[0], .location = Location.zero };
        } else {
            // return .{ .value = "false", .location = Location.zero };
            return error.OutOfTerminals;
        }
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
                const C = pointer.child;
                var results = std.ArrayList(C).init(self.allocator);

                while (!self.shouldSkip()) {
                    const result = self.structGenInner(C) catch {
                        break;
                    };

                    try results.append(result);
                }

                return LOC(U){ .value = results.items, .location = Location.zero };
            },
            else => {},
        }
    }

    unreachable;
}

pub fn structGen(comptime T: type, allocator: std.mem.Allocator, output: Output) !T {
    const terminals_with_depths = try Flattener.flattenOutput(allocator, output);
    Flattener.printFlattenedOutput(terminals_with_depths);
    std.mem.reverse(Flattener.TerminalWithNonTerminals, terminals_with_depths.items);

    var struct_gen = StructGen{ .allocator = allocator, .terminals_with_depths = terminals_with_depths };
    return try struct_gen.structGenInner(T);
}
