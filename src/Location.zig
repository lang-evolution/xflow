const std = @import("std");
const Parser = @import("./Parser.zig");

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
        loc_value: T,
        location: Location = Location.zero,
    };
}

const MAX_POINTERS = 1000;

const CachedPointer = struct {
    name: []const u8,
};

pub fn applyLocation(comptime T: type) type {
    const cached_pointers: [MAX_POINTERS]CachedPointer = undefined;
    const cached_pointers_offset = 0;
    return applyLocationInner(T, cached_pointers, cached_pointers_offset);
}

fn applyLocationInner(comptime T: type, cached_pointers: [MAX_POINTERS]CachedPointer, cached_pointers_offset: usize) type {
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
                    new_field.type = applyLocationInner(field.type, cached_pointers, cached_pointers_offset);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;

                return LOC(@Type(.{ .Struct = new_struct }));
            },
            .Pointer => |old_pointer| {
                if (comptime old_pointer.size == .One) {
                    for (0..cached_pointers_offset) |cached_pointers_index| {
                        const cached_pointer = cached_pointers[cached_pointers_index];
                        if (std.mem.eql(u8, cached_pointer.name, @typeName(T))) {
                            return T;
                        }
                    }

                    var new_cached_pointers: [MAX_POINTERS]CachedPointer = cached_pointers;
                    new_cached_pointers[cached_pointers_offset] = CachedPointer{ .name = @typeName(T) };
                    const new_cached_pointers_offset = cached_pointers_offset + 1;
                    
                    var new_pointer = old_pointer;
                    new_pointer.child = applyLocationInner(new_pointer.child, new_cached_pointers, new_cached_pointers_offset);
                    return LOC(@Type(.{ .Pointer = new_pointer }));
                } else {
                    var new_pointer = old_pointer;
                    new_pointer.child = applyLocationInner(new_pointer.child, cached_pointers, cached_pointers_offset);
                    return LOC(@Type(.{ .Pointer = new_pointer }));
                }
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = applyLocationInner(field.type, cached_pointers, cached_pointers_offset);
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
