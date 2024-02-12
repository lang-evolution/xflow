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
                    new_fields[field_index] = .{
                        .name = field.name,
                        .type = DeepApplyLOC(field.type),
                        .default_value = field.default_value,
                        .is_comptime = field.is_comptime,
                        .alignment = field.alignment,
                    };
                }

                return @Type(.{
                    .Struct = .{
                        .layout = str.layout,
                        .fields = &new_fields,
                        .decls = str.decls,
                        .is_tuple = str.is_tuple,
                    },
                });
            },
            else => {},
        }
    }

    unreachable;
}

test {
    const Struct0 = struct {
        name: []const u8,
        value: []const u8,
    };

    const Struct0LOC = DeepApplyLOC(Struct0);
    _ = Struct0LOC;
}
