const std = @import("std");
const Type = std.builtin.Type;

const HandlerFn = *const fn (comptime self: anytype, comptime T: type) Type;

pub fn iterType(comptime T: type, comptime D: type, comptime handler_data: *D) Type {
    comptime {
        switch (@typeInfo(T)) {
            .Struct => |old_struct| {
                var new_fields: [old_struct.fields.len]std.builtin.Type.StructField = undefined;
                for (old_struct.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = @Type(handler_data.handlerFn(iterType(field.type, D, handler_data), false));
                    new_fields[field_index] = new_field;
                }

                var new_struct = old_struct;
                new_struct.fields = &new_fields;
                return .{ .Struct = new_struct };
            },
            .Union => |old_union| {
                var new_fields: [old_union.fields.len]std.builtin.Type.UnionField = undefined;
                for (old_union.fields, 0..) |field, field_index| {
                    var new_field = field;
                    new_field.type = @Type(handler_data.handlerFn(iterType(field.type, D, handler_data), false));
                    new_fields[field_index] = new_field;
                }

                var new_union = old_union;
                new_union.fields = &new_fields;
                return .{ .Union = new_union };
            },
            .Pointer => |old_pointer| {
                var new_pointer = old_pointer;
                new_pointer = new_pointer;
                // new_pointer.child = handler_data.handlerFn(iterType(old_pointer.child, D, handler_data));
                return .{ .Pointer = new_pointer };

                // if (new_pointer.size == .One) {
                //     const C = new_pointer.child;
                //     var waiting_pointer_ref: ?*Type = null;
                //     for (self.waiting_pointers) |waiting_pointer| {
                //         if (std.mem.eql(u8, waiting_pointer.name, @typeName(C))) {
                //             waiting_pointer_ref = waiting_pointer.ref;
                //         }
                //     }

                //     if (waiting_pointer_ref) |ref| {
                //         new_pointer.child = Ref(self.appendRef(ref));
                //     } else {
                //         var waiting_pointer_value: Type = @typeInfo(RecursiveLOCInvalidType);
                //         const waiting_pointer = &waiting_pointer_value;
                //         self.waiting_pointers = shared.appendToArray(WaitingPointer, self.waiting_pointers, .{
                //             .name = @typeName(C),
                //             .ref = waiting_pointer,
                //             .pointer_data = old_pointer,
                //         });

                //         // result = waiting_pointer;
                //         new_pointer.child = Ref(self.appendRef(waiting_pointer));
                //     }
                // } else {
                //     new_pointer.child = self.augmentWithRefs(old_pointer.child);
                //     result = @constCast(&.{ .Pointer = new_pointer });
                // }
            },
            else => {
                return @typeInfo(T);
            },
        }
    }
}
