const std = @import("std");
const Parser = @import("./Parser.zig");
const Location = @import("./Location.zig");
const LOC = Location.LOC;

const ConvertedPointer = struct {
    fully_qualified_name: []const u8,
    names_to_update: []const []const u8,
};

converted_pointers: []const ConvertedPointer = &.{},

const ApplyLocation = @This();

fn replaceSliceIndex(comptime T: type, slice: []const T, index: usize, new_value: T) []const T {
    var copy: [slice.len]T = undefined;
    for (0..slice.len) |loop_index| {
        if (index == loop_index) {
            copy[loop_index] = new_value;
        } else {
            copy[loop_index] = slice[loop_index];
        }
    }
    return &copy;
}

pub fn applyLocation(comptime T: type) type {
    var apply_location = ApplyLocation{};
    return apply_location.applyLocationInner(T);
}

fn appendConvertedPointer(self: *ApplyLocation, comptime fully_qualified_name: []const u8) void {
    const new_converted_pointers: []const ConvertedPointer = &.{.{ .fully_qualified_name = fully_qualified_name, .names_to_update = &.{} }};
    self.converted_pointers = self.converted_pointers ++ new_converted_pointers;
}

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
                    const C = old_pointer.child;
                    for (0..self.converted_pointers.len) |converted_pointer_index| {
                        var converted_pointer = self.converted_pointers[converted_pointer_index];
                        if (std.mem.eql(u8, converted_pointer.fully_qualified_name, @typeName(C))) {
                            
                            const new_pointer = old_pointer;
                            const ty = @Type(.{ .Pointer = new_pointer });
                            const new_names: []const []const u8 = &.{@typeName(ty)};
                            converted_pointer.names_to_update = converted_pointer.names_to_update ++ new_names;
                            self.converted_pointers = replaceSliceIndex(ConvertedPointer, self.converted_pointers, converted_pointer_index, converted_pointer);
                            return ty;
                        }
                    }

                    var new_pointer = old_pointer;
                    self.appendConvertedPointer(@typeName(C));
                    new_pointer.child = self.applyLocationInner(new_pointer.child);
                    for (self.converted_pointers) |converted_pointer| {
                        for (converted_pointer.names_to_update) |pointer_to_update| {
                            @compileLog("asdf", pointer_to_update);
                        }
                    }
                    return @Type(.{ .Pointer = new_pointer });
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
            else => {
                return T;
            },
        }
    }
}
