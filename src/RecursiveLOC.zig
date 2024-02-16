/// Here we resursively apply LOC (Location information) to a data structure.
/// Since we're dealing with recursion we have to do pointer manipulation.
/// Pointer manipulation however won't work on normal Zig builtin @typeInfo structs
/// since they deep copy everything once @typeInfo is converted back to a type.
/// Therefore we delay the conversion to types by storing references to builtin.Types
/// inside a Ref type. First we convert to ref types and add the location information.
/// Then we convert back from ref types.
const std = @import("std");
const shared = @import("./shared.zig");
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const testing = std.testing;
const Type = std.builtin.Type;

const RecursiveLOC = @This();

waiting_pointers: []WaitingPointer = &.{},
refs: []*Type = &.{},
removed_refs: []RemovedRef = &.{},

const RemovedRef = struct {
    ref: *Type,
    conversion_result: type,
};

const WaitingPointer = struct {
    name: []const u8,
    ref: *Type,
    pointer_data: std.builtin.Type.Pointer,
};

const RecursiveLOCInvalidType = struct {
    recursive_loc_field_should_never_exist: void,
};

// Recover this '_' through comptime @typeName hackery
fn Ref(comptime _: usize) type {
    return packed struct { ref_field_should_never_exist: void };
}

fn refInnerValue(self: *RecursiveLOC, comptime ref: anytype) ?*Type {
    const replace_first = "RecursiveLOC.Ref(";
    const name = @typeName(ref);
    const starts_with_prefix = name.len > replace_first.len and std.mem.eql(u8, name[0..replace_first.len], replace_first);

    if (starts_with_prefix) {
        const replace_last = ")";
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
        if (Parser.getTerminalDefault(T)) |_| {
            return T;
        } else if (T == []const u8) {
            return T;
        }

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
                        new_pointer.child = Ref(self.appendRef(ref));
                    } else {
                        var waiting_pointer_value: Type = @typeInfo(RecursiveLOCInvalidType);
                        const waiting_pointer = &waiting_pointer_value;
                        self.waiting_pointers = shared.appendToArray(WaitingPointer, self.waiting_pointers, .{
                            .name = @typeName(C),
                            .ref = waiting_pointer,
                            .pointer_data = old_pointer,
                        });

                        // result = waiting_pointer;
                        new_pointer.child = Ref(self.appendRef(waiting_pointer));
                    }
                    result = @constCast(&.{ .Pointer = new_pointer });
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

        return Location.LOC(Ref(self.appendRef(result)));
    }
}

fn getLOCValueType(comptime T: type) ?type {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            if (str.fields.len > 0) {
                const value_type = str.fields[0].type;
                if (Location.LOC(value_type) == T) {
                    return value_type;
                }
            }
        },
        else => {},
    }

    return null;
}

fn removeRefs(self: *RecursiveLOC, comptime R: type) type {
    comptime {
        var T = R;

        var maybe_ref: ?*Type = null;

        if (self.refInnerValue(T)) |ref| {

            for (self.removed_refs) |removed_ref| {
                if (ref == removed_ref.ref) {
                    return removed_ref.conversion_result;
                }
            }
            
            maybe_ref = ref;
            T = @Type(ref.*);
        }

        if (Parser.getTerminalDefault(T)) |_| {
            return Location.LOC(T);
        }

        if (getLOCValueType(T)) |loc_value_type| {
            return Location.LOC(self.removeRefs(loc_value_type));
        }

        var result: type = undefined;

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
                result = @Type(.{ .Struct = new_struct });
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
                result = @Type(.{ .Union = new_union });
            },
            .Pointer => |old_pointer| {
                var new_pointer = old_pointer;
                new_pointer.alignment = 1;
                if (new_pointer.size == .One) {
                    // new_pointer.child = self.removeRefs(old_pointer.child);
                    result = @Type(.{ .Pointer = new_pointer });
                } else {
                    new_pointer.child = self.removeRefs(old_pointer.child);
                    result = @Type(.{ .Pointer = new_pointer });
                }
            },
            else => {
                result = T;
            },
        }

        if (maybe_ref) |ref| {
            self.removed_refs = shared.appendToArray(RemovedRef, self.removed_refs, .{ .ref = ref, .conversion_result = result });
        }

        return result;
    }
}

pub fn apply(comptime T: type) type {
    var recursive_loc = RecursiveLOC{};
    _ = recursive_loc.augmentWithRefs(T);
    const R = recursive_loc.augmentWithRefs(T);
    return recursive_loc.removeRefs(R);
}
