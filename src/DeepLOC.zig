const std = @import("std");
const DeepLOC = @This();
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const LOC = Location.LOC;

waiting_pointers: []WaitingPointer = @constCast(&.{}),

const WaitingPointer = struct {
    name: []const u8,
};

fn appendToArray(comptime T: type, arr1: []T, item: T) []T {
    const a: []const T = arr1;
    const b: []const T = &.{item};
    const c = a ++ b;
    return @constCast(c);
}

fn applyInner(self: *DeepLOC, comptime T: type) type {
    if (comptime Parser.getTerminalDefault(T)) |_| {
        return LOC(T);
    } else if (comptime T == []const u8) {
        return LOC([]const u8);
    } else {
        var result: type = undefined;

        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                inline for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyInner(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                result = LOC(@Type(.{ .Struct = new_struct }));
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyInner(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                result = LOC(@Type(.{ .Union = new_union }));
            },
            .Pointer => |old_pointer| {
                if (old_pointer.size == .One) {
                    self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(old_pointer.child) });
                    result = old_pointer.child;
                } else {
                    var new_pointer = old_pointer;
                    new_pointer.child = self.apply(new_pointer.child);
                    result = @Type(.{ .Pointer = new_pointer });
                }
            },
            else => {
                result = T;
            },
        }

        return result;
    }
}

pub fn apply(comptime T: type) type {
    var deep_loc = DeepLOC{};
    return deep_loc.applyInner(T);
}
