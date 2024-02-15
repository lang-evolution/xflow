const std = @import("std");
const DeepLOC = @This();
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const LOC = Location.LOC;

waiting_pointers: []WaitingPointer = @constCast(&.{}),
converted_types: []ConvertedType = @constCast(&.{}),
deleteme_last_waiting_pointer: type = undefined,

const WaitingPointer = struct {
    name: []const u8,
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

fn getInnerLOC(comptime T: type) ?type {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            if (str.fields.len >= 1) {
                const inner_field = str.fields[0].type;
                if (LOC(inner_field) == T) {
                    return inner_field;
                }
            }
        },
        else => {},
    }

    return null;
}

fn replaceVoid(self: *DeepLOC, comptime T: type, comptime R: type) type {
    if (getInnerLOC(T)) |inner_field| {
        return LOC(self.replaceVoid(inner_field, R));
    } else if (Parser.getTerminalDefault(T)) |_| {
        return T;
    } else if (T == []const u8) {
        return []const u8;
    } else {
        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                inline for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.replaceVoid(field.type, R);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                return @Type(.{ .Struct = new_struct });
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.replaceVoid(field.type, R);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return @Type(.{ .Union = new_union });
            },
            .Pointer => |old_pointer| {
                var new_pointer = old_pointer;
                new_pointer.child = self.replaceVoid(old_pointer.child, R);
                return LOC(@Type(.{ .Pointer = new_pointer }));
            },
            .Void => {
                return R;
            },
            else => {
                return T;
            },
        }
    }
}

fn applyInner(self: *DeepLOC, comptime T: type) type {
    if (comptime Parser.getTerminalDefault(T)) |_| {
        return LOC(T);
    } else if (comptime T == []const u8) {
        return LOC([]const u8);
    } else {
        var result: type = undefined;

        var last_waiting_pointer: ?type = null;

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
                        var waiting_pointer: type = void;
                        self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(C) });
                        waiting_pointer = self.applyInner(pointer.child);
                        waiting_pointer = self.replaceVoid(waiting_pointer, waiting_pointer);

                        last_waiting_pointer = waiting_pointer;
                        self.deleteme_last_waiting_pointer = waiting_pointer;

                        var new_pointer = pointer;
                        new_pointer.child = waiting_pointer;
                        result = @Type(.{ .Pointer = new_pointer });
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

        return result;
    }
}

pub fn apply(comptime T: type) type {
    var ty: type = T;
    var deep_loc = DeepLOC{};
    @compileLog("----------- SECOND");

    ty = deep_loc.applyInner(T);
    ty = deep_loc.replaceVoid(ty, deep_loc.deleteme_last_waiting_pointer);
    
    return ty;
}
