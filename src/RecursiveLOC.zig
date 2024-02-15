const std = @import("std");
const shared = @import("./shared.zig");
const Location = @import("./Location.zig");
const testing = std.testing;
const Type = std.builtin.Type;

const RecursiveLOC = @This();

waiting_pointers: []WaitingPointer = &.{},
refs: []*Type = &.{},

const WaitingPointer = struct {
    name: []const u8,
    ref: *Type,
};

const RecursiveLOCInvalidType = struct {};

// Recover this '_' through comptime @typeName hackery
fn Ref(comptime _: usize) type {
    return packed struct { __ref_dummy: void };
}

fn refInnerValue(self: *RecursiveLOC, comptime ref: anytype) ?*Type {
    if (@hasField(ref, "__ref_dummy")) {
        const replace_first = "RecursiveLOC.Ref(";
        const replace_last = ")";
        const name = @typeName(ref);
        const number_chars: []const u8 = name[replace_first.len .. name.len - replace_last.len];

        const number = std.fmt.parseInt(usize, number_chars, 10) catch {
            @compileError("Failed to parse '" ++ name ++ "' as Ref; Expected format: 'RecursiveLOC.Ref(1)'");
        };

        return self.refs[number];
    } else {
        return null;
    }
}

fn appendRef(self: *RecursiveLOC, ref: *Type) usize {
    const current_ref_index = self.refs.len;
    self.refs = shared.appendToArray(*Type, self.refs, ref);
    return current_ref_index;
}

fn augmentWithRefs(self: *RecursiveLOC, comptime T: type) type {
    comptime {
        var result: *Type = undefined;

        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.augmentWithRefs(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                result = @constCast(&.{ .Struct = new_struct });
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.augmentWithRefs(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                result = @constCast(&.{ .Union = new_union });
            },
            .Pointer => |old_pointer| {
                var new_pointer = old_pointer;

                if (new_pointer.size == .One) {
                    const C = new_pointer.child;
                    var waiting_pointer_ref: ?*Type = null;
                    for (self.waiting_pointers) |waiting_pointer| {
                        if (std.mem.eql(u8, waiting_pointer.name, @typeName(C))) {
                            waiting_pointer_ref = waiting_pointer.ref;
                        }
                    }

                    if (waiting_pointer_ref) |ref| {
                        result = ref;
                    } else {
                        var waiting_pointer_value: Type = @typeInfo(RecursiveLOCInvalidType);
                        const waiting_pointer = &waiting_pointer_value;
                        self.waiting_pointers = shared.appendToArray(WaitingPointer, self.waiting_pointers, .{
                            .name = @typeName(C),
                            .ref = waiting_pointer,
                        });

                        result = waiting_pointer;
                    }
                } else {
                    new_pointer.child = self.augmentWithRefs(old_pointer.child);
                    result = @constCast(&.{ .Pointer = new_pointer });
                }
            },
            else => {
                result = @constCast(&@typeInfo(T));
            },
        }

        for (self.waiting_pointers) |waiting_pointer| {
            if (std.mem.eql(u8, waiting_pointer.name, @typeName(T))) {
                waiting_pointer.ref.* = result.*;
            }
        }

        return Ref(self.appendRef(result));
    }
}

fn removeRefs(self: *RecursiveLOC, comptime R: type) type {
    comptime {
        var T = R;
        if (self.refInnerValue(T)) |ref| {
            @compileLog(T, ref);
            T = @Type(ref.*);
        }

        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.removeRefs(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                return @Type(.{ .Struct = new_struct });
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.removeRefs(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return @Type(.{ .Union = new_union });
            },
            .Pointer => |old_pointer| {
                _ = old_pointer;
                @compileError("need tohandle pointers");
                // var new_pointer = old_pointer;

                // if (new_pointer.size == .One) {
                // }
            },
            else => {
                return T;
            },
        }
    }
}

pub fn apply(comptime T: type) type {
    var recursive_loc = RecursiveLOC{};
    const R = recursive_loc.augmentWithRefs(T);
    return recursive_loc.removeRefs(R);
}
