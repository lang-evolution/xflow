const std = @import("std");
const shared = @import("./shared.zig");
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");
const testing = std.testing;
const Type = std.builtin.Type;

const PtrLOC = @This();

const WaitingPointer = struct {
    name: []const u8,
    ref: *Type,
    ptr_data: Type.Pointer,
};

const ApplyResult = struct {
    ty: Type,
    waiting_pointers: []const WaitingPointer,
};

const RecursiveLOCInvalidType = struct {
    recursive_loc_field_should_never_exist: void,
};

fn getLOCType(comptime T: type) ?type {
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

fn isTerminal(comptime T: Type) bool {
    switch (T) {
        .Struct => |str| {
            for (str.fields) |field| {
                if (std.mem.eql(u8, field.name, "__findme_is_terminal")) {
                    return true;
                }
            }
        },
        else => {},
    }

    return false;
}

fn replaceWaitingPointers(comptime waiting_pointers: []const WaitingPointer, comptime T: Type) void {
    for (waiting_pointers) |waiting_pointer| {
        if (std.mem.eql(u8, shared.prettyPrintType(@Type(T)), shared.prettyPrintType(waiting_pointer.ptr_data.child))) {
            var old_pointer = waiting_pointer.ptr_data;
            old_pointer.child = @Type(T);
            waiting_pointer.ref.* = .{ .Pointer = old_pointer };
        }
    }
}

fn applyInner(comptime T: Type, comptime waiting_pointers: []const WaitingPointer) ApplyResult {
    comptime {
        if (isTerminal(T)) {
            // return .{ .ty = @typeInfo(Location.LOC(@Type(T))), .waiting_pointers = waiting_pointers };
            return .{ .ty = T, .waiting_pointers = waiting_pointers };
        } else if (@Type(T) == []const u8) {
            return .{ .ty = T, .waiting_pointers = waiting_pointers };
        }

        var result: ApplyResult = undefined;

        var new_waiting_pointers: []const WaitingPointer = waiting_pointers;

        switch (T) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                var new_struct = old_struct;
                for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    const apply_result = applyInner(@typeInfo(field.type), new_waiting_pointers);
                    new_waiting_pointers = apply_result.waiting_pointers;

                    replaceWaitingPointers(new_waiting_pointers, .{ .Struct = new_struct });

                    new_field.type = Location.LOC(@Type(apply_result.ty));
                    new_fields[field_index] = new_field;
                }

                new_struct.fields = &new_fields;
                result = .{ .ty = .{ .Struct = new_struct }, .waiting_pointers = new_waiting_pointers };
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                var new_union = old_union;
                for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    const apply_result = applyInner(@typeInfo(field.type), new_waiting_pointers);
                    new_waiting_pointers = apply_result.waiting_pointers;

                    replaceWaitingPointers(new_waiting_pointers, .{ .Union = new_union });

                    new_field.type = Location.LOC(@Type(apply_result.ty));
                    new_fields[field_index] = new_field;
                }

                new_union.fields = &new_fields;
                result = .{ .ty = .{ .Union = new_union }, .waiting_pointers = new_waiting_pointers };
            },
            .Pointer => |old_pointer| {
                var new_pointer = old_pointer;
                new_pointer = new_pointer;
                const C = new_pointer.child;

                if (new_pointer.size == .One) {
                    var waiting_pointer_ref: ?*Type = null;
                    for (waiting_pointers) |waiting_pointer| {
                        if (std.mem.eql(u8, waiting_pointer.name, @typeName(C))) {
                            waiting_pointer_ref = waiting_pointer.ref;
                        }
                    }
                    if (waiting_pointer_ref) |ref| {
                        result = .{ .ty = ref.*, .waiting_pointers = new_waiting_pointers };
                    } else {
                        var waiting_pointer_value: Type = @typeInfo(old_pointer.child);
                        const ref = &waiting_pointer_value;

                        const additional_waiting_pointers: []const WaitingPointer = &.{.{
                            .ptr_data = old_pointer,
                            .ref = ref,
                            .name = @typeName(C),
                        }};

                        new_waiting_pointers = new_waiting_pointers ++ additional_waiting_pointers;

                        result = applyInner(waiting_pointer_value, new_waiting_pointers);
                    }
                } else {
                    const apply_result = applyInner(@typeInfo(old_pointer.child), new_waiting_pointers);
                    new_pointer.child = Location.LOC(@Type(apply_result.ty));
                    return .{ .ty = .{ .Pointer = new_pointer }, .waiting_pointers = apply_result.waiting_pointers };
                }
            },
            else => {
                result = .{ .ty = @typeInfo(Location.LOC(@Type(T))), .waiting_pointers = new_waiting_pointers };
            },
        }

        return result;
    }
}

pub fn apply(comptime T: type) type {
    const result = applyInner(@typeInfo(T), @constCast(&.{}));
    return Location.LOC(@Type(result.ty));
}
