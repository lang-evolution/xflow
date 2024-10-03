const std = @import("std");
const testing = std.testing;
const Type = std.builtin.Type;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

pub fn initPayload(allocator: std.mem.Allocator, comptime T: type) !T {
    var payload: T = undefined;
    const fields = @typeInfo(T).@"struct".fields;
    inline for (fields) |field| {
        @field(payload, field.name) = try field.type.alloc(allocator);
    }
    return payload;
}

pub fn payloadBufferSize(comptime T: anytype) usize {
    comptime {
        var size: usize = @sizeOf(PayloadHeader(T));

        const fields = @typeInfo(T).Struct.fields;
        for (fields) |field| {
            size += field.type.size;
        }
        return size;
    }
}

pub fn PayloadHeader(comptime T: type) type {
    comptime {
        const str = @typeInfo(T).@"struct";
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
        return @Type(.{ .@"struct" = .{
            .layout = .@"packed",
            .fields = &new_fields,
            .decls = &.{},
            .is_tuple = false,
        } });
    }
}

pub fn serialize(comptime T: type, payload: T, payload_buffer: []u8) []u8 {
    var byte_offset: usize = 0;

    var header: PayloadHeader(T) = undefined;

    const fields = @typeInfo(T).@"struct".fields;

    inline for (fields) |field| {
        const field_used_items = @field(payload, field.name).used;
        @field(header, field.name) = field_used_items;
    }

    const header_bytes = std.mem.toBytes(header);
    std.mem.copyForwards(u8, payload_buffer[byte_offset..], &header_bytes);

    byte_offset += header_bytes.len;

    inline for (fields) |field| {
        const field_used = @field(payload, field.name).used;
        const field_buffer = @field(payload, field.name).buffer;
        const buffer_bytes = std.mem.sliceAsBytes(field_buffer[0..field_used]);
        std.mem.copyForwards(u8, payload_buffer[byte_offset..], buffer_bytes);
        byte_offset += buffer_bytes.len;
    }

    return payload_buffer[0..byte_offset];
}

pub fn deserialize(comptime T: type, payload_buffer: []u8) T {
    var byte_offset: usize = 0;

    var deserialized: T = undefined;

    const payload_header: *align(1) PayloadHeader(T) = std.mem.bytesAsValue(PayloadHeader(T), &payload_buffer[byte_offset]);
    byte_offset += @sizeOf(PayloadHeader(T));

    const fields = @typeInfo(T).@"struct".fields;
    inline for (fields) |field| {
        const used = @field(payload_header, field.name);

        const slice_type = @typeInfo(field.type).@"struct".fields[0].type;
        const item_type = @typeInfo(slice_type).@"pointer".child;

        const additional_offset = @sizeOf(item_type) * used;
        const buffer = payload_buffer[byte_offset .. byte_offset + additional_offset];
        const deserialized_items = std.mem.bytesAsSlice(item_type, buffer);

        @field(deserialized, field.name).buffer = @alignCast(deserialized_items);
        @field(deserialized, field.name).used = used;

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
        diffs: DoubleSlice(Diff, 100),
        others: DoubleSlice(Other, 100),
    };

    var payload = try initPayload(alloc, Payload);

    payload.diffs.buffer[2].x = 3000;
    payload.others.buffer[9].z = 9001;
    payload.diffs.used = 3;
    payload.others.used = 10;

    const payload_buffer = try alloc.alloc(u8, 10000);

    const serialize_result = serialize(Payload, payload, payload_buffer);
    const deserialized = deserialize(Payload, serialize_result);

    try testing.expectEqual(3000, deserialized.diffs.buffer[2].x);
    try testing.expectEqual(9001, deserialized.others.buffer[9].z);
}
