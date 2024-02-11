const std = @import("std");
const testing = std.testing;
const Parser = @import("./Parser.zig");
const Output = Parser.Output;
const LOC = Parser.LOC;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
remaining_output: Output,

const StructGen = @This();
// fn consumeNextOutput(output: Output, comptime T: type) !struct { T, Output } {
//     if (output.inner_left) |inner_left| {
//         return consumeNextOutput(inner_left.*) catch {

//         };
//     }

//     const current_output = self.remaining_output;

// }

fn structGenInner(self: *StructGen, comptime T: type) !std.ArrayList(T) {
    _ = self;
    return error.A;
}

pub fn structGen(comptime T: type, allocator: std.mem.Allocator, output: Output) !T {
    var struct_gen = StructGen{ .allocator = allocator, .remaining_output = output };
    return (try struct_gen.structGenInner(T)).items[0];
}

test {}

// pub fn structGen(comptime T: type, allocator: std.mem.Allocator, output: Output) !std.ArrayList(T) {
//     const U = @typeInfo(T).Struct.fields[0].type;
//     var results = std.ArrayList(T).init(allocator);

//     if (std.mem.startsWith(u8, output.result, "__gen_ent_")) {
//         if (U == []const u8) {
//             if (output.token) |token| {
//                 if (token.lexeme) |lexeme| {
//                     try results.append(LOC([]const u8){
//                         .value = lexeme,
//                         .location = Location.zero,
//                     });
//                 }
//             }
//         }

//         if (output.inner_left) |_| {
//             return error.GenEntMustBeTerminal;
//         }
//         if (output.inner_right) |_| {
//             return error.GenEntMustBeTerminal;
//         }
//     } else if (std.mem.startsWith(u8, output.result, "__gen_el2_")) {
//         if (output.inner_left) |inner_left| {
//             try results.appendSlice((try structGen(T, allocator, inner_left.*)).items);
//         }
//         if (output.inner_right) |inner_right| {
//             try results.appendSlice((try structGen(T, allocator, inner_right.*)).items);
//         }
//         return results;
//     } else {
//         switch (@typeInfo(U)) {
//             .Struct => |str| {
//                 var inner = std.ArrayList(LOC([]const u8)).init(allocator);

//                 if (output.inner_left) |inner_left| {
//                     try inner.appendSlice((try structGen(LOC([]const u8), allocator, inner_left.*)).items);
//                 }

//                 if (output.inner_right) |inner_right| {
//                     try inner.appendSlice((try structGen(LOC([]const u8), allocator, inner_right.*)).items);
//                 }

//                 // for (inner.items) |item| {
//                 //     std.debug.print("\nitem {any}\n", .{item.value});
//                 // }

//                 const result_value = (try allocator.alloc(U, 1))[0];
//                 var result = .{ .value = result_value, .location = Location.zero };

//                 inline for (str.fields, 0..) |field, field_index| {
//                     std.debug.print("\nfield {s}\n", .{field.name});
//                     @field(result.value, field.name) = inner.items[field_index];
//                 }

//                 try results.append(result);
//             },
//             else => {},
//         }
//     }
//     //         },
//     //         .Pointer => |pointer| {
//     //             // var results = std.ArrayList(pointer.child).init(allocator);
//     //             // @compileLog(pointer);
//     //             _ = pointer;
//     //             // result.value = &.{
//     //             //     .{ .value = .{ .name = .{ .value = "a" }, .ty = .{ .value = "b" } } },
//     //             // };
//     //         },
//     //         else => {},
//     //     }
//     // }

//     return results;
// }
