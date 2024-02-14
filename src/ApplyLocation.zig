const std = @import("std");
const Parser = @import("./Parser.zig");
const Location = @import("./Location.zig");
const LOC = Location.LOC;

const ConvertedPointer = struct {
    fully_qualified_name: []const u8,
};

const PointerToReplace = struct {
    fully_qualified_name: []const u8,
    new_type: ?type,
};

converted_pointers: []const ConvertedPointer = &.{},
pointers_to_replace: []const PointerToReplace = &.{},

const ApplyLocation = @This();

pub fn applyLocation(comptime T: type) type {
    var apply_location = ApplyLocation{};
    return apply_location.applyLocationInner(T);
}

fn appendConvertedPointer(self: *ApplyLocation, comptime fully_qualified_name: []const u8) void {
    const new_converted_pointers: []const ConvertedPointer = &.{.{ .fully_qualified_name = fully_qualified_name }};
    self.converted_pointers = self.converted_pointers ++ new_converted_pointers;
}

fn appendPointerToReplace(self: *ApplyLocation, comptime fully_qualified_name: []const u8, new_type: ?type) void {
    const new_pointer_to_replace: []const PointerToReplace = &.{.{ .fully_qualified_name = fully_qualified_name, .new_type = new_type }};
    self.pointers_to_replace = self.pointers_to_replace ++ new_pointer_to_replace;
}

fn applyPointersToReplace(self: *ApplyLocation, comptime T: type) type {
    if (comptime Parser.getTerminalDefault(T)) |_| {
        return T;
    } else if (comptime T == []const u8) {
        return []const u8;
    } else {
        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                inline for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyPointersToReplace(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                return @Type(.{ .Struct = new_struct });
            },
            .Pointer => |old_pointer| {
                if (comptime old_pointer.size == .One) {
                    const C = old_pointer.child;

                    for (self.pointers_to_replace) |pointer| {
                        @compileLog(pointer.fully_qualified_name, @typeName(C));
                        if (std.mem.eql(u8, pointer.fully_qualified_name, @typeName(C))) {
                           return pointer.new_type;
                        }
                    }
                    
                    return self.applyPointersToReplace(T);
                } else {
                    var new_pointer = old_pointer;
                    new_pointer.child = self.applyPointersToReplace(new_pointer.child);
                    return @Type(.{ .Pointer = new_pointer });
                }
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                inline for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = self.applyPointersToReplace(field.type);
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return @Type(.{ .Union = new_union });
            },
            else => {
                return T;
            },
        }
    }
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
                    for (self.converted_pointers) |converted_pointer| {
                        if (std.mem.eql(u8, converted_pointer.fully_qualified_name, @typeName(C))) {
                            return T;
                        }
                    }

                    var new_pointer = old_pointer;
                    self.appendConvertedPointer(@typeName(C));
                    new_pointer.child = self.applyLocationInner(new_pointer.child);
                    self.appendPointerToReplace(@typeName(C), new_pointer.child);
                    
                    return self.applyPointersToReplace(@Type(.{ .Pointer = new_pointer }));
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
