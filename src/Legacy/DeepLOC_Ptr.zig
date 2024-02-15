const std = @import("std");
const DeepLOC = @This();
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const LOC = Location.LOC;

waiting_pointers: []WaitingPointer = @constCast(&.{}),
converted_types: []ConvertedType = @constCast(&.{}),

const WaitingPointer = struct {
    name: []const u8,
    ptr: *type,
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

fn isLOC(comptime T: type) bool {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            return LOC(str.fields[0].type) == T;
        },
    }

    return false;
}

fn applyInner(self: *DeepLOC, comptime T: type) type {
    if (comptime Parser.getTerminalDefault(T)) |_| {
        return LOC(T);
    } else if (comptime T == []const u8) {
        return LOC([]const u8);
    } else {
        var result: type = undefined;

        var do_not_add_converted = false;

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

                    // TODO - only add to waiting pointer if pointer is not already waiting,
                    // also scan inside the pointer
                    
                    const C = old_pointer.child;
                    // var ty: type = void;
                    const new_pointer = old_pointer;
                    result = @Type(.{ .Pointer = new_pointer });
                    const ty_ptr = &result;
                    self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(C), .ptr = ty_ptr });

                    do_not_add_converted = true;
                    // ty_ptr.* = i32;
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

        if (!do_not_add_converted) {
            var converted_type_exists = false;
            for (self.converted_types) |converted_type| {
                if (std.mem.eql(u8, converted_type.name, @typeName(T))) {
                    converted_type_exists = true;
                    break;
                }
            }

            if (!converted_type_exists) {
                const new_converted = .{ .name = @typeName(T), .ty = result };
                self.converted_types = appendToArray(ConvertedType, self.converted_types, new_converted);
            }
        }

        return result;
    }
}

pub fn apply(comptime T: type) type {
    var deep_loc = DeepLOC{};

    const ty: type = deep_loc.applyInner(T);

    for (deep_loc.waiting_pointers) |waiting_pointer| {
        @compileLog(waiting_pointer.name);
        waiting_pointer.ptr.* = u64;
    }

    return ty;
}
