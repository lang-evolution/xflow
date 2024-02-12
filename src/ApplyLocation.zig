const std = @import("std");
const Parser = @import("./Parser.zig");
const Location = @import("./Location.zig");

const LOC = Location.LOC;

const MAX_POINTERS = 1000;

used_pointers: [MAX_POINTERS][]const u8 = undefined,
used_pointer_current: usize = 0,

const ApplyLocation = @This();

fn applyLocationInner(self: *ApplyLocation, comptime T: type) type {
    if (comptime Parser.getTerminalDefault(T)) |_| {
        return LOC(T);
    } else if (comptime T == []const u8) {
        return LOC([]const u8);
    } else {
        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                inline for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyLocationInner(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;

                return LOC(@Type(.{ .Struct = new_struct }));
            },
            .Pointer => |old_pointer| {
                if (comptime old_pointer.size == .One) {
                    for (0..self.used_pointer_current) |used_pointer_index| {
                        if (std.mem.eql(u8, self.used_pointers[used_pointer_index], @typeName(T))) {
                            return T;
                        }
                    }
                    self.used_pointers[self.used_pointer_current] = @typeName(T);
                    self.used_pointer_current += 1;
                    
                    var new_pointer = old_pointer;
                    new_pointer.child = self.applyLocationInner(new_pointer.child);
                    return LOC(@Type(.{ .Pointer = new_pointer }));
                } else {
                    var new_pointer = old_pointer;
                    new_pointer.child = self.applyLocationInner(new_pointer.child);
                    return LOC(@Type(.{ .Pointer = new_pointer }));
                }
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyLocationInner(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return LOC(@Type(.{ .Union = new_union }));
            },
            .Void => |old_void| {
                return LOC(@Type(.{ .Void = old_void }));
            },
            else => {
                return T;
            },
        }
    }
}

pub fn applyLocation(comptime T: type) type {
    var apply_location = ApplyLocation{};
    return apply_location.applyLocationInner(T);
}

test {
    const UnionStruct = union(enum) {
        asdf: []const u8,
    };

    const ArrayStruct = struct {
        value: []const u8,
    };

    const Struct = struct {
        name: []const u8,
        value: []const u8,
        array_struct: []const ArrayStruct,
        union_struct: UnionStruct,
    };

    const Struct0LOC = applyLocation(Struct);
    _ = Struct0LOC;
}
