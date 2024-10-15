const std = @import("std");
const Renderer = @import("./Renderer.zig");
// const payload = @import("./payload.zig");
// const Preprocessor = @import("./Preprocessor.zig");

// // 128 Megabytes
// // const memory_size = 1024 * 1024 * 128;

// // var alloc_buffer: [memory_size]u8 = undefined;
// // var fba = std.heap.FixedBufferAllocator.init(&alloc_buffer);
// // const allocator = fba.allocator();

var render_buffer: [Renderer.DOMItems.as_bytes_size]u8 = undefined;

pub fn main() !void {
    std.debug.print("front says hi\n", .{});
}

// // var output_buffer: [memory_size]u8 = undefined;
// // var output_size: usize = 0;

export fn renderBufferStart() usize {
    return @intFromPtr(&render_buffer[0]);
}

export fn render() void {
    const dom_items = Renderer.DOMItems.fromBytes(render_buffer);

    // for (dom_items.slicedBuffer()) |dom_item| {
        
    // }
    
    std.debug.print("used: {}\n", .{dom_items.used});
}

// pub fn str_len(input: anytype) usize {
//     for (input, 0..) |val, index| {
//         if (val == 0) {
//             return index;
//         }
//     }
//     return input.len - 1;
// }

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
