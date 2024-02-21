const std = @import("std");
const testing = std.testing;
const Location = @import("./Location.zig");
const LOC = Location.LOC;
const Type = std.builtin.Type;

fn isLOCAlready(comptime T: type) bool {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            if (str.fields.len > 0) {
                return LOC(str.fields[0].type) == T;
            }
        },
        else => {},
    }

    return false;
}

fn isTerminal(comptime T: type) bool {
    switch (@typeInfo(T)) {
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

pub fn SL(comptime T: type) type {
    // if (isLOCAlready(T)) {
    //     return T;
    // }

    // if (isTerminal(T)) {
    //     return LOC(T);
    // }

    @compileLog(@typeInfo(T));

    return LOC(T);

    // switch (@typeInfo(T)) {
    //     .Struct => |old_struct| {
    //         var new_struct = old_struct;
    //         var new_fields: [old_struct.fields.len]Type.StructField = undefined;
    //         for (old_struct.fields, 0..) |field, field_index| {
    //             var new_field = field;
    //             new_field.type = LOC(field.type);
    //             new_fields[field_index] = new_field;
    //         }
    //         new_struct.fields = &new_fields;
    //         return LOC(@Type(.{ .Struct = new_struct }));
    //     },
    //     .Union => |old_union| {
    //         var new_union = old_union;
    //         var new_fields: [old_union.fields.len]Type.UnionField = undefined;
    //         for (old_union.fields, 0..) |field, field_index| {
    //             var new_field = field;
    //             new_field.type = LOC(field.type);
    //             new_fields[field_index] = new_field;
    //         }
    //         new_union.fields = &new_fields;
    //         return LOC(@Type(.{ .Union = new_union }));
    //     },
    //     .Pointer => |ptr| {
    //         // if (ptr.size == .Slice) {
    //         //     ptr.child = LOC(ptr.child);
    //         // }
    //         return @Type(.{ .Pointer = ptr });
    //     },
    //     else => {
    //         return LOC(T);
    //     },
    // }
}

test "isLOCAlready" {
    try testing.expectEqual(isLOCAlready(LOC(u32)), true);
    try testing.expectEqual(isLOCAlready(u32), false);
    try testing.expectEqual(isLOCAlready(SL(u32)), true);
}
