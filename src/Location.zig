const std = @import("std");

offset_start: u64,
offset_end: u64,

line_start: u64,
line_end: u64,

column_start: u64,
column_end: u64,

const Location = @This();

pub const zero: Location = .{
    .offset_start = 0,
    .offset_end = 0,
    .line_start = 0,
    .line_end = 0,
    .column_start = 0,
    .column_end = 0,
};

pub fn range(start: Location, end: Location) Location {
    return .{
        .offset_start = start.offset_start,
        .offset_end = end.offset_end,
        .line_start = start.line_start,
        .line_end = end.line_end,
        .column_start = start.column_start,
        .column_end = end.column_end,
    };
}

pub fn LOC(comptime T: type) type {
    return struct {
        value: T,
        location: Location = Location.zero,
    };
}

pub fn DeepApplyLOC(comptime T: type) type {
    const already_applied = switch (@typeInfo(T)) {
        .Struct => |str| LOC(str.fields[0].type) == T,
        else => false,
    };

    if (already_applied) {
        return T;
    } else if (T == []const u8) {
        return LOC([]const u8);
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var new_fields: [str.fields.len]std.builtin.Type.StructField = undefined;
                inline for (str.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = DeepApplyLOC(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = str;
                new_struct.fields = &new_fields;
                return @Type(.{ .Struct = new_struct });
            },
            .Pointer => |pointer| {
                var new_pointer = pointer;
                new_pointer.child = DeepApplyLOC(new_pointer.child);
                return @Type(.{ .Pointer = new_pointer });
            },
            else => {},
        }
    }

    unreachable;
}

test {

    // const UnionStruct = union(enum) {
    // };

    const ArrayStruct = struct {
        value: []const u8,
    };

    const Struct = struct {
        name: []const u8,
        value: []const u8,
        array_struct: []const ArrayStruct,
    };

    const Struct0LOC = DeepApplyLOC(Struct);
    _ = Struct0LOC;
}
