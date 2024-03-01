const std = @import("std");
const testing = std.testing;
const Type = std.builtin.Type;

pub fn validatePayloadStruct(comptime T: type) void {
    comptime {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                for (str.fields) |field| {
                    switch (@typeInfo(field.type)) {
                        .Struct => |inner_struct| {
                            if (!std.mem.eql(u8, inner_struct.fields[0].name, "buffer")) {
                                @compileError("first field must have name 'buffer'");
                            }
                            if (!std.mem.eql(u8, inner_struct.fields[1].name, "used_items")) {
                                @compileError("second field must have name 'used_items'");
                            }
                            switch (@typeInfo(inner_struct.fields[0].type)) {
                                .Pointer => |pointer| {
                                    if (pointer.size != .Slice) {
                                        @compileError("buffer must be type slice");
                                    }
                                    if (pointer.alignment != 1) {
                                        @compileError("buffer must have alignment 1");
                                    }
                                },
                                else => {
                                    @compileError("buffer must be type slice");
                                },
                            }
                            if (inner_struct.fields[1].type != u32) {
                                @compileError("used_items must have type u32");
                            }
                        },
                        else => {
                            @compileError("Fields of payload struct must be structs containing the fields 'buffer' and 'used_items'");
                        },
                    }
                }
            },
            else => {
                @compileError("payload struct requires a struct");
            },
        }
    }
}

pub fn PayloadHeader(comptime T: type) type {
    comptime {
        validatePayloadStruct(T);

        const str = @typeInfo(T).Struct;
        var new_fields: [str.fields.len]Type.StructField = undefined;
        for (str.fields, 0..) |field, field_index| {
            new_fields[field_index] = Type.StructField{
                .alignment = 0,
                .default_value = null,
                .is_comptime = false,
                .name = field.name,
                .type = u32,
            };
        }
        return @Type(.{ .Struct = .{
            .layout = .Packed,
            .fields = &new_fields,
            .decls = &.{},
            .is_tuple = false,
        } });
    }
}

pub fn serialize(comptime T: type, payload: T, payload_buffer: []u8) []u8 {
    validatePayloadStruct(T);

    var byte_offset: usize = 0;

    var header: PayloadHeader(T) = undefined;

    const fields = @typeInfo(T).Struct.fields;

    inline for (fields) |field| {
        const field_used_items = @field(@field(payload, field.name), "used_items");
        @field(header, field.name) = field_used_items;
    }

    const header_bytes = std.mem.toBytes(header);
    std.mem.copyForwards(u8, payload_buffer[byte_offset..], &header_bytes);

    byte_offset += header_bytes.len;

    inline for (fields) |field| {
        const field_used_items = @field(@field(payload, field.name), "used_items");
        const field_buffer = @field(@field(payload, field.name), "buffer");
        const buffer_bytes = std.mem.sliceAsBytes(field_buffer[0..field_used_items]);
        std.mem.copyForwards(u8, payload_buffer[byte_offset..], buffer_bytes);
        byte_offset += buffer_bytes.len;
    }

    return payload_buffer[0..byte_offset];
}

pub fn deserialize(comptime T: type, payload_buffer: []u8) T {
    validatePayloadStruct(T);

    var byte_offset: usize = 0;

    var deserialized: T = undefined;

    const payload_header: *align(1) PayloadHeader(T) = std.mem.bytesAsValue(PayloadHeader(T), &payload_buffer[byte_offset]);
    byte_offset += @sizeOf(PayloadHeader(T));

    const fields = @typeInfo(T).Struct.fields;
    inline for (fields) |field| {
        const used_items = @field(payload_header, field.name);

        const slice_type = @typeInfo(field.type).Struct.fields[0].type;
        const item_type = @typeInfo(slice_type).Pointer.child;

        const additional_offset = @sizeOf(item_type) * used_items;
        const buffer = payload_buffer[byte_offset .. byte_offset + additional_offset];
        const deserialized_items = std.mem.bytesAsSlice(item_type, buffer);

        @field(@field(deserialized, field.name), "buffer") = deserialized_items;
        @field(@field(deserialized, field.name), "used_items") = used_items;

        byte_offset += additional_offset;
    }

    return deserialized;
}

test "PayloadHeader" {
    _ = PayloadHeader(struct {
        diffs: struct {
            buffer: []align(1) struct { x: u64, y: [4]u8 },
            used_items: u32,
        },
    });
}

test "Serialize" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const Diff = struct {
        x: u64 = 0,
        y: [4]u8 = [_]u8{0} ** 4,
    };

    const Other = struct {
        z: u64 = 0,
    };

    const Payload = struct {
        diffs: struct {
            buffer: []align(1) Diff,
            used_items: u32,
        },
        others: struct {
            buffer: []align(1) Other,
            used_items: u32,
        },
    };

    const diffs_buffer = try alloc.alloc(Diff, 100);
    @memset(diffs_buffer, .{});

    const others_buffer = try alloc.alloc(Other, 100);
    @memset(others_buffer, .{});

    diffs_buffer[2].x = 3000;
    others_buffer[9].z = 9001;

    const payload_buffer = try alloc.alloc(u8, 10000);

    const payload: Payload = .{
        .diffs = .{
            .buffer = diffs_buffer,
            .used_items = 3,
        },
        .others = .{
            .buffer = others_buffer,
            .used_items = 10,
        },
    };

    const serialize_result = serialize(Payload, payload, payload_buffer);
    const deserialized = deserialize(Payload, serialize_result);

    try testing.expectEqual(deserialized.diffs.buffer[2].x, 3000);
    try testing.expectEqual(deserialized.others.buffer[9].z, 9001);
}
