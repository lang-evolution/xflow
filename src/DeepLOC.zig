const std = @import("std");
const DeepLOC = @This();

waiting_pointers: []WaitingPointer,

const WaitingPointer = struct {
    name: []const u8,
};


// fn applyInner(self: *DeepLOC



// const Field = struct {
//     name: []const u8,
//     ty: *const ScanType,
// };

// const ScanType = union {
//     Struct: struct {
//         fields: []const Field,
//     },
//     Pointer: struct {
//         child: *const ScanType,
//         one: bool,
//     },
//     Union: struct {
//         fields: []const Field,
//     },
//     Opaque: type,
// };

// fn appendToArray(comptime T: type, arr1: []T, item: T) []T {
//     const a: []const T = arr1;
//     const b: []const T = &.{ item };
//     const c = a ++ b;
//     return @constCast(c);
// }

// fn fromBuiltinType(self: *DeepLOC, comptime T: type) ScanType {
//     var result: ScanType = undefined;

//     switch (@typeInfo(T)) {
//         .Struct => |str| {
//             var sc_fields: [str.fields.len]Field = undefined;
//             for (str.fields, 0..) |field, field_index| {
//                 sc_fields[field_index] = .{ .name = field.name, .ty = &self.fromBuiltinType(field.type) };
//             }
//             result = ScanType{ .Struct = .{ .fields = &sc_fields } };
//         },
//         .Pointer => |pointer| {
//             if (pointer.size == .One) {
//                 var waiting_pointer: ScanType = undefined;

//                 self.waiting_pointers = appendToArray(WaitingPointer, self.waiting_pointers, .{ .name = @typeName(T), .ref = &waiting_pointer });

//                 result = ScanType{
//                     .Pointer = .{
//                         .child = &waiting_pointer,
//                         .one = true,
//                     },
//                 };
//             } else {
//                 result = ScanType{
//                     .Pointer = .{
//                         .child = &self.fromBuiltinType(pointer.child),
//                         .one = pointer.size == .One,
//                     },
//                 };
//             }
//         },
//         .Union => |uni| {
//             var sc_fields: [uni.fields.len]Field = undefined;
//             for (uni.fields, 0..) |field, field_index| {
//                 sc_fields[field_index] = .{ .name = field.name, .ty = &self.fromBuiltinType(field.type) };
//             }
//             result = ScanType{ .Union = .{ .fields = &sc_fields } };
//         },
//         else => {
//             result = ScanType{ .Opaque = T };
//         },
//     }

//     for (self.waiting_pointers) |*waiting_pointer| {
//         if (std.mem.eql(u8, waiting_pointer.name, @typeName(T))) {
//             waiting_pointer.ref = &result;
//         }
//     }

//     return result;
// }

// // fn toBuiltinType(comptime T: Type

// // TODO
// // While some fields found, replace

// pub fn apply(comptime T: type) type {
//     var deep_loc = DeepLOC{ .waiting_pointers = &.{} };
//     const scan_types = deep_loc.fromBuiltinType(T);
//     _ = scan_types;

//     return T;
// }
