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
const MAX_LOCATIONS = 100;

const CoveredPointer = struct {
    fully_qualified_name: []const u8,
    used_locations: [MAX_LOCATIONS]*type,
    used_location_current: usize,
};

pub fn applyLocation(comptime T: type) type {
    const covered_pointers: [MAX_POINTERS]CoveredPointer = undefined;
    const covered_pointers_offset: usize = comptime 0;
    return applyLocationInner(T, @constCast(&covered_pointers), @constCast(&covered_pointers_offset));
}

fn applyLocationInner(comptime T: type, covered_pointers: *[MAX_POINTERS]CoveredPointer, covered_pointers_offset: *usize) type {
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
                    new_field.type = applyLocationInner(field.type, covered_pointers, covered_pointers_offset);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;

                return LOC(@Type(.{ .Struct = new_struct }));
            },
            .Pointer => |old_pointer| {
                const C = old_pointer.child;
                if (comptime old_pointer.size == .One) {
                    for (0..covered_pointers_offset.*) |covered_pointers_index| {
                        var covered_pointer = covered_pointers[covered_pointers_index];
                        if (std.mem.eql(u8, covered_pointer.fully_qualified_name, @typeName(C))) {
                            covered_pointer.used_locations[covered_pointer.used_location_current] = @constCast(&T);
                            covered_pointer.used_location_current += 1;
                            return T;
                        }
                        covered_pointers[covered_pointers_index] = covered_pointer;
                    }

                    // const cov = comptime covered_pointers;
                    // const off = comptime covered_pointers_offset.*;
                    // cov[0] = CoveredPointer{
                    //     .fully_qualified_name = @typeName(C),
                    //     .used_locations = undefined,
                    //     .used_location_current = 0,
                    // };

                    var new_pointer = old_pointer;
                    new_pointer.child = applyLocationInner(new_pointer.child, covered_pointers, covered_pointers_offset);
                    // new_pointer.child = applyCoveredPointers(new_pointer.child, new_covered_pointers, new_covered_pointers_offset);
                    // @compileLog(new_covered_pointers[covered_pointers_offset]);
                    return @Type(.{ .Pointer = new_pointer });
                } else {
                    var new_pointer = old_pointer;
                    new_pointer.child = applyLocationInner(new_pointer.child, covered_pointers, covered_pointers_offset);
                    return LOC(@Type(.{ .Pointer = new_pointer }));
                }
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = applyLocationInner(field.type, covered_pointers, covered_pointers_offset);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return LOC(@Type(.{ .Union = new_union }));
            },
            else => {
                return T;
            },
        }
    }
}

fn applyCoveredPointers(comptime T: type, covered_pointers: *[MAX_POINTERS]CoveredPointer, covered_pointers_offset: *usize) type {
    switch (@typeInfo(T)) {
        .Struct => |old_struct| {
            var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
            inline for (old_struct.fields, 0..) |field, field_index| {
                var new_field = field;
                new_field.type = applyCoveredPointers(field.type, covered_pointers, covered_pointers_offset);
                new_fields[field_index] = new_field;
            }

            var new_struct = old_struct;
            new_struct.fields = &new_fields;

            return @Type(.{ .Struct = new_struct });
        },
        .Pointer => |old_pointer| {
            if (comptime old_pointer.size == .One) {} else {}
        },
        .Union => |old_union| {
            var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
            inline for (old_union.fields, 0..) |field, field_index| {
                var new_field = field;
                new_field.type = applyCoveredPointers(field.type, covered_pointers, covered_pointers_offset);
                new_fields[field_index] = new_field;
            }

            var new_union = old_union;
            new_union.fields = &new_fields;
            return @Type(.{ .Union = new_union });
        },
        else => {},
    }
    return T;
}

const expect = @import("std").testing.expect;

// test "address of syntax" {
//     comptime {
//     // Get the address of a variable:
//     const x: i32 = 1234;
//     const x_ptr = &x;

//     // Dereference a pointer:
//     try expect(x_ptr.* == 1234);

//     // When you get the address of a const variable, you get a const single-item pointer.
//     try expect(@TypeOf(x_ptr) == *const i32);

//     // If you want to mutate the value, you'd need an address of a mutable variable:
//     var y: i32 = 5678;
//     const y_ptr = &y;
//     try expect(@TypeOf(y_ptr) == *i32);
//     y_ptr.* += 1;
//     try expect(y_ptr.* == 5679);
//     }
// }
