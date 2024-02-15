const std = @import("std");
const DeepLOC = @This();
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const LOC = Location.LOC;

waiting_pointers: []WaitingPointer = @constCast(&.{}),
converted_types: []ConvertedType = @constCast(&.{}),

const WaitingPointer = struct {
    name: []const u8,
    pointer: *type,
};

const ConvertedType = struct {
    name: []const u8,
    ty: type,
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
            .Pointer => |pointer| {
                const C = pointer.child;
                if (pointer.size == .One) {
                    var waiting_pointer_exists = false;
                    for (self.waiting_pointers) |waiting_pointer| {
                        if (std.mem.eql(u8, waiting_pointer.name, @typeName(C))) {
                            waiting_pointer_exists = true;
                        }
                    }

                    if (waiting_pointer_exists) {
                        return void;
                    } else {
                        var waiting_pointer_value: type = void;
                        var waiting_pointer: *type = &waiting_pointer_value;
                        self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(C), .pointer = waiting_pointer });
                        waiting_pointer_value = self.applyInner(pointer.child);

                        var new_pointer = pointer;
                        new_pointer.child = waiting_pointer_value;
                        result = @Type(.{ .Pointer = new_pointer });
                        // waiting_pointer
                        waiting_pointer = @constCast(&@typeInfo(result).Pointer.child);
                    }
                } else {
                    var new_pointer = pointer;
                    new_pointer.child = self.applyInner(C);
                    result = LOC(@Type(.{ .Pointer = new_pointer }));
                }
            },
            else => {
                result = T;
            },
        }

        self.converted_types = appendToArray(ConvertedType, self.converted_types, .{ .name = @typeName(T), .ty = T });

        return result;
    }
}

fn replaceWaitingPointers(self: *DeepLOC) void {
    for (self.waiting_pointers) |waiting_pointer| {
        for (self.converted_types) |converted_type| {
            if (std.mem.eql(u8, waiting_pointer.name, converted_type.name)) {
                @compileLog("asdf");
                waiting_pointer.pointer.* = converted_type.ty;
            }
        }
    }
}

pub fn apply(comptime T: type) type {
    var deep_loc = DeepLOC{};
    const ty = deep_loc.applyInner(T);
    deep_loc.replaceWaitingPointers();
    return ty;
}
