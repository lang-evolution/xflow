const std = @import("std");
const Location = @import("./Location.zig");
const Parser = @import("./Parser.zig");

const DeepLOC = @This();

waiting_pointers: []WaitingPointer,
// converted_types: []ConvertedType,
converted_pointers: []ConvertedPointer,

// const ConvertedType = struct {
//     name: []const u8,
//     ty: ScanType,
// };

const ConvertedPointer = struct {
    ref: *const ScanType,
    ty: type,
};

const WaitingPointer = struct {
    name: []const u8,
    ref: *ScanType,
};

const Field = struct {
    name: []const u8,
    ty: *const ScanType,
};

// This is necessary because we cannot do pointer manipulation
// on builtin types due to them being deep-copied on @Type(...)

const ScanType = union(enum) {
    Struct: struct {
        fields: []const Field,
    },
    Pointer: struct {
        child: *const ScanType,
        data: std.builtin.Type.Pointer,
    },
    Union: struct {
        fields: []const Field,
        tag_type: ?type,
    },
    LOC: *const ScanType,
    Opaque: type,
};

fn appendToArray(comptime T: type, arr1: []T, item: T) []T {
    const a: []const T = arr1;
    const b: []const T = &.{item};
    const c = a ++ b;
    return @constCast(c);
}

fn fromBuiltinType(comptime self: *DeepLOC, comptime T: type) ScanType {
    var result: ScanType = undefined;

    if (Parser.getTerminalDefault(T)) |_| {
        return ScanType{ .LOC = &ScanType{ .Opaque = T } };
    } else if (T == []const u8) {
        return ScanType{ .Opaque = T };
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var sc_fields: [str.fields.len]Field = undefined;
                for (str.fields, 0..) |field, field_index| {
                    sc_fields[field_index] = .{ .name = field.name, .ty = &self.fromBuiltinType(field.type) };
                }
                result = ScanType{ .LOC = &ScanType{ .Struct = .{ .fields = &sc_fields } } };
            },
            .Pointer => |pointer| {
                const C = pointer.child;
                if (pointer.size == .One) {
                    var waiting_pointer_ref: ?*ScanType = null;
                    for (self.waiting_pointers) |waiting_pointer| {
                        if (std.mem.eql(u8, waiting_pointer.name, @typeName(T))) {
                            waiting_pointer_ref = waiting_pointer.ref;
                        }
                    }

                    if (waiting_pointer_ref) |ref| {
                        result = ScanType{
                            .Pointer = .{
                                .child = ref,
                                .data = pointer,
                            },
                        };
                    } else {
                        var waiting_pointer_value: ScanType = ScanType{ .Opaque = void };
                        const waiting_pointer = &waiting_pointer_value;
                        self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(C), .ref = waiting_pointer });

                        result = ScanType{
                            .Pointer = .{
                                .child = waiting_pointer,
                                .data = pointer,
                            },
                        };
                    }
                } else {
                    result = ScanType{
                        .Pointer = .{
                            .child = &ScanType{ .LOC = &self.fromBuiltinType(pointer.child) },
                            .one = pointer.size == .One,
                        },
                    };
                }
            },
            .Union => |uni| {
                var sc_fields: [uni.fields.len]Field = undefined;
                for (uni.fields, 0..) |field, field_index| {
                    sc_fields[field_index] = .{ .name = field.name, .ty = &self.fromBuiltinType(field.type) };
                }
                result = ScanType{ .LOC = &ScanType{ .Union = .{ .fields = &sc_fields, .tag_type = uni.tag_type } } };
            },
            else => {
                result = ScanType{ .LOC = &ScanType{ .Opaque = T } };
            },
        }

        for (self.waiting_pointers) |*waiting_pointer| {
            if (std.mem.eql(u8, waiting_pointer.name, @typeName(T))) {
                @compileLog(result);
                waiting_pointer.ref.* = result;
                @compileLog(result);
                // waiting_pointer.ref.* = ScanType{ .Opaque = u64 };
            }
        }

        return result;
    }
}

fn toBuiltinType(self: *DeepLOC, comptime S: ScanType) type {
    switch (S) {
        .Struct => |str| {
            var fields: [str.fields.len]std.builtin.Type.StructField = undefined;
            for (str.fields, 0..) |field, field_index| {
                fields[field_index] = .{
                    .name = @ptrCast(field.name),
                    .type = self.toBuiltinType(field.ty.*),
                    .default_value = null,
                    .is_comptime = false,
                    .alignment = 0,
                };
            }
            return @Type(.{
                // TODO save struct data in scantypes
                .Struct = .{
                    .layout = .Auto,
                    .fields = &fields,
                    .decls = &.{},
                    .is_tuple = false,
                },
            });
        },
        .Pointer => |ptr| {
            var existing_converted_pointer_type: ?type = null;
            for (self.converted_pointers) |converted_pointer| {
                if (converted_pointer.ref == ptr.child) {
                    existing_converted_pointer_type = converted_pointer.ty;
                }
            }

            var new_ptr = ptr.data;
            if (existing_converted_pointer_type) |existing_type| {
                new_ptr.child = existing_type;
            } else {
                self.converted_pointers = appendToArray(ConvertedPointer, self.converted_pointers, .{ .ref = ptr.child, .ty = new_ptr.child });
                new_ptr.child = self.toBuiltinType(ptr.child.*);
            }

            return @Type(.{ .Pointer = new_ptr });
        },
        .Union => |uni| {
            var fields: [uni.fields.len]std.builtin.Type.UnionField = undefined;
            for (uni.fields, 0..) |field, field_index| {
                fields[field_index] = .{
                    .name = @ptrCast(field.name),
                    .type = self.toBuiltinType(field.ty.*),
                    .alignment = 0,
                };
            }

            return @Type(.{
                .Union = .{
                    .layout = .Auto,
                    .fields = &fields,
                    .decls = &.{},
                    .tag_type = uni.tag_type,
                },
            });
        },
        .Opaque => |ty| {
            return ty;
        },
        .LOC => |loc| {
            return Location.LOC(self.toBuiltinType(loc.*));
        },
    }
}

// TODO
// While some fields found, replace

pub fn apply(comptime T: type) type {
    var deep_loc = DeepLOC{
        .waiting_pointers = &.{},
        .converted_pointers = &.{},
    };
    const scan_type = deep_loc.fromBuiltinType(T);
    return deep_loc.toBuiltinType(scan_type);
}
