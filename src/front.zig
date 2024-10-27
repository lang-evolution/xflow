const std = @import("std");
const Renderer = @import("./Renderer.zig");
const Preprocessor = @import("./Preprocessor.zig");

var render_buffer: [Renderer.DOMItems.as_bytes_size]u8 = undefined;
var ancestors_buffer: Renderer.Ancestors = undefined;
var free_text_buffer: Preprocessor.BuiltinString = undefined;
var element_name_buffer: Preprocessor.BuiltinString = undefined;
var prop_or_attribute_key_buffer: Preprocessor.BuiltinString = undefined;
var prop_or_attribute_value_buffer: Preprocessor.BuiltinString = undefined;

pub fn main() !void {}

// // var output_buffer: [memory_size]u8 = undefined;
// // var output_size: usize = 0;

export fn renderBufferStart() usize {
    return @intFromPtr(&render_buffer[0]);
}

extern "for_zig" fn loadAncestors(ancestors_buffer_start: usize, ancestors_buffer_size: usize) void;
extern "for_zig" fn renderFreeText(id: u32, buffer_start: usize, buffer_size: usize) void;
extern "for_zig" fn renderElement(id: u32, buffer_start: usize, buffer_size: usize) void;
extern "for_zig" fn renderPropOrAttribute(key_buffer_start: usize, key_buffer_size: usize, value_buffer_start: usize, value_buffer_size: usize, prop_or_attribute: bool) void;
extern "for_zig" fn renderSave(save_index: u32) void;

fn get(bytes: *[Renderer.DOMItems.as_bytes_size]u8) Renderer.DOMItems {
    var double_slice: Renderer.DOMItems = undefined;
    double_slice.used = std.mem.bytesAsValue(u32, bytes[0..@sizeOf(u32)]).*;
    double_slice.buffer = @constCast(@alignCast(std.mem.bytesAsSlice(Renderer.DOMItem, bytes[@sizeOf(u32)..])));
    return double_slice;
}

export fn render() void {

    const dom_items = Renderer.DOMItems.fromBytes(&render_buffer);
    
    const ancestors_buffer_start = @intFromPtr(&ancestors_buffer[0]);
    const ancestors_buffer_size = @sizeOf(Renderer.Ancestors);

    for (dom_items.slicedBuffer()) |dom_item| {
        ancestors_buffer = dom_item.ancestors;

        loadAncestors(ancestors_buffer_start, ancestors_buffer_size);

        switch (dom_item.item_variant) {
            .text => |text| {
                free_text_buffer = text.value;
                renderFreeText(dom_item.id, @intFromPtr(&free_text_buffer[0]), str_len(free_text_buffer));
            },
            .element => |element| {
                element_name_buffer = element.name;
                renderElement(dom_item.id, @intFromPtr(&element_name_buffer[0]), str_len(element_name_buffer));
            },
            .prop_or_attribute => |prop_or_attribute| {
                prop_or_attribute_key_buffer = prop_or_attribute.key;
                prop_or_attribute_value_buffer = prop_or_attribute.value;
                renderPropOrAttribute(@intFromPtr(&prop_or_attribute_key_buffer[0]), str_len(prop_or_attribute_key_buffer),
                    @intFromPtr(&prop_or_attribute_value_buffer[0]), str_len(prop_or_attribute_value_buffer), prop_or_attribute.prop_or_attribute == .Prop);
            },
            .save => |save_index| {
                _ =save_index;
                // renderSave(save_index);
            }
        }
    }

    std.debug.print("used: {}\n", .{dom_items.used});
}

pub fn str_len(input: anytype) usize {
    for (input, 0..) |val, index| {
        if (val == 0) {
            return index;
        }
    }
    return input.len - 1;
}

// extern "for_zig" fn createElement(parent_id: u32, id: u32, name_ptr: usize, name_len: usize, after: bool) void;
// extern "for_zig" fn setAttribute(parent_id: u32, name_ptr: usize, name_len: usize, value_ptr: usize, value_len: usize) void;
// extern "for_zig" fn appendFreeText(parent_id: u32, value_ptr: usize, value_len: usize) void;
// extern "for_zig" fn addSaveHandler(parent_id: u32, render_context_save_index: u32) void;
// extern "for_zig" fn addDeleteHandler(parent_id: u32, render_context_delete_index: u32) void;
// extern "for_zig" fn sendActionPayload(payload_ptr: usize, payload_len: usize) void;

// export fn render() void {
//     const render_payload = payload.deserialize(Renderer.RenderPayload, &render_buffer);

//     for (render_payload.diffs.buffer) |diff| {
//         createElement(diff.parent_id, diff.id, @intFromPtr(&diff.element_name), str_len(diff.element_name), diff.after);
//     }

//     for (render_payload.attributes.buffer) |attribute| {
//         setAttribute(attribute.parent_id, @intFromPtr(&attribute.name), str_len(attribute.name), @intFromPtr(&attribute.value), str_len(attribute.value));
//     }

//     for (render_payload.free_texts.buffer) |free_text| {
//         appendFreeText(free_text.parent_id, @intFromPtr(&free_text.value), str_len(free_text.value));
//     }

//     for (render_payload.save_actions.buffer) |save_action| {
//         addSaveHandler(save_action.parent_id, save_action.render_context_save_index);
//     }

//     for (render_payload.delete_actions.buffer) |delete_action| {
//         addDeleteHandler(delete_action.parent_id, delete_action.render_context_delete_index);
//     }
// }

// var save_input_buffer: [Preprocessor.builtin_string_len]u8 = undefined;

// export fn saveInputBufferStart() usize {
//     return @intFromPtr(&save_input_buffer[0]);
// }

// export fn saveInputBufferSize() usize {
//     return Preprocessor.builtin_string_len;
// }

// export fn saveInputRecieved(render_context_save_index: usize) void {
//     const action_payload = Renderer.ActionPayload {
//         .action = .save,
//         .action_index = render_context_save_index,
//         .input = save_input_buffer,
//     };
//     const payload_bytes = std.mem.toBytes(action_payload);
//     sendActionPayload(@intFromPtr(&payload_bytes), payload_bytes.len);
//     std.debug.print("sending save with input \"{s}\"\n", .{std.mem.sliceTo(@as([]const u8, @ptrCast(&save_input_buffer)), 0)});
// }

// export fn deleteTriggered(render_context_delete_index: usize) void {
//     const action_payload = Renderer.ActionPayload {
//         .action = .delete,
//         .action_index = render_context_delete_index,
//     };
//     const payload_bytes = std.mem.toBytes(action_payload);
//     sendActionPayload(@intFromPtr(&payload_bytes), payload_bytes.len);
// }
