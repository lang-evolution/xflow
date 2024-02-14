const std = @import("std");
const DeepLOC = @This();
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const LOC = Location.LOC;

waiting_pointers: []WaitingPointer = @constCast(&.{}),
converted_types: []ConvertedType = @constCast(&.{}),

const ConvertedType = struct {
    name: []const u8,
    ty: type,
};

const WaitingPointer = struct {
    name: []const u8,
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
                    const C = old_pointer.child;
                    var converted_type: ?type = null;
                    for (self.converted_types) |loop_converted_type| {
                        if (std.mem.eql(u8, loop_converted_type.name, @typeName(C))) {
                            converted_type = loop_converted_type.ty;
                            break;
                        }
                    }

                    if (converted_type) |converted_type_inner| {
                        result = converted_type_inner;
                    } else {
                        @compileLog("waiting");
                        self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(C) });
                        do_not_add_converted = true;
                        result = void;
                    }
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

    var ty: type = T;

    while (true) {
        @compileLog("LOOP START -----");
        ty = deep_loc.applyInner(T);
        if (deep_loc.waiting_pointers.len == 0) {
            return ty;
        }
        deep_loc.waiting_pointers = @constCast(&.{});
        @compileLog("LOOP END -----");
    }

    return ty;
}
