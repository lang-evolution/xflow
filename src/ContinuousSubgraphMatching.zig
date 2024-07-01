const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const c = @cImport({
    @cInclude("ContinuousSubgraphMatching.h");
});

pub fn StringStorage(max_strings: u32) type {
    return struct {
        pub const Strings = DoubleSlice([]const u8, max_strings);

        strings: Strings,

        pub fn init(alloc: std.mem.Allocator) !@This() {
            return .{
                .strings = try Strings.alloc(alloc),
            };
        }

        pub fn add(self: *@This(), str: []const u8) !c_uint {
            for (self.strings.slicedBuffer(), 0..) |existing_str, existing_index| {
                if (std.mem.eql(u8, str, existing_str)) {
                    return @truncate(existing_index);
                }
            }

            const current_index = self.strings.used;
            try self.strings.append(str);
            return current_index;
        }

        fn get(self: *@This(), index: u32) ![]const u8 {
            if (index >= self.strings.used) {
                return error.StringStorageOutOfBounds;
            } else {
                return self.strings.buffer[index];
            }
        }
    };
}

pub fn printMatchesAndReset(graphflow: *c.GraphflowInstance, string_storage_query: anytype, string_storage_delta: anytype) !void {
    std.debug.print("Printing Delta Matches\n", .{});
    while (true) {
        const match_pop_result: c.MatchPopResult = c.pop_matches(graphflow);
        if (match_pop_result.empty) {
            break;
        } else {
            if (match_pop_result.add) {
                std.debug.print("Add:\n", .{});
            } else {
                std.debug.print("Remove:\n", .{});
            }
            for (0..match_pop_result.match_array_size) |match_array_index| {
                const string_left = try string_storage_query.get(@truncate(match_array_index));
                const string_right = try string_storage_delta.get(@truncate(match_pop_result.match_array[match_array_index]));
                std.debug.print("    {s} = {s}\n", .{string_left, string_right});
            }
            std.debug.print("\n", .{});
        }
    }
}

test "Continuous Subgraph Matching" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const graphflow: *c.GraphflowInstance = c.graphflow_new() orelse return error.GraphflowInitFailed;

    var string_storage_query = try StringStorage(9000).init(alloc);
    const comment_id_label = try string_storage_query.add("Comment Id");
    const comment_title_label = try string_storage_query.add("Comment Title");
    const comment_body_label = try string_storage_query.add("Comment Body");

    c.add_query_vertex(graphflow, 0, comment_id_label);
    c.add_query_vertex(graphflow, 1, comment_title_label);
    c.add_query_vertex(graphflow, 2, comment_body_label);
    c.add_query_edge(graphflow, 0, 1, 0);
    c.add_query_edge(graphflow, 0, 2, 0);

    c.init_query(graphflow);

    var string_storage_delta = try StringStorage(9000).init(alloc);
    const comment_id_value0 = try string_storage_delta.add("CommentId:session0:post0:id0");
    const comment_title_value0 = try string_storage_delta.add("CommentId:session0:post0:id0:titleval0");
    const comment_body_value0 = try string_storage_delta.add("CommentId:session0:post0:id0:bodyval0");

    c.add_vertex(graphflow, comment_id_value0, comment_id_label);
    c.add_vertex(graphflow, comment_title_value0, comment_title_label);
    c.add_vertex(graphflow, comment_body_value0, comment_body_label);
    c.add_edge(graphflow, comment_id_value0, comment_title_value0, 0);
    c.add_edge(graphflow, comment_id_value0, comment_body_value0, 0);

    const comment_id_value1 = try string_storage_delta.add("CommentId:session0:post0:id1");
    const comment_title_value1 = try string_storage_delta.add("CommentId:session0:post0:id1:titleval1");
    const comment_body_value1 = try string_storage_delta.add("CommentId:session0:post0:id1:bodyval1");

    c.add_vertex(graphflow, comment_id_value1, comment_id_label);
    c.add_vertex(graphflow, comment_title_value1, comment_title_label);
    c.add_vertex(graphflow, comment_body_value1, comment_body_label);
    c.add_edge(graphflow, comment_id_value1, comment_title_value1, 0);
    c.add_edge(graphflow, comment_id_value1, comment_body_value1, 0);

    // c.add_vertex(graphflow, 10, 0);
    // c.add_vertex(graphflow, 11, 0);
    // c.add_vertex(graphflow, 12, 0);
    // c.add_edge(graphflow, 10, 11, 0);
    // c.add_edge(graphflow, 10, 12, 0);
    // c.add_edge(graphflow, 12, 11, 0);

    // try printMatchesAndReset(graphflow, &string_storage_query, &string_storage_delta);

    c.remove_edge(graphflow, comment_id_value0, comment_title_value0, 0);
    
    // try printMatchesAndReset(graphflow, &string_storage_query, &string_storage_delta);
}

test "Complex Subgraphs" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const graphflow: *c.GraphflowInstance = c.graphflow_new() orelse return error.GraphflowInitFailed;

    var string_storage_query = try StringStorage(9000).init(alloc);
    
    const post_id_label = try string_storage_query.add("Post Id");
    const post_title_label = try string_storage_query.add("Post Title");

    const comment_id_label = try string_storage_query.add("Comment Id");
    const comment_post_id_label = try string_storage_query.add("Comment Post Id");
    const comment_body_label = try string_storage_query.add("Comment Body");

    const tag_id_label = try string_storage_query.add("Tag Id");
    const tag_post_id_label = try string_storage_query.add("Tag Post Id");
    const tag_value_label = try string_storage_query.add("Tag Value");

    c.add_query_vertex(graphflow, 0, post_id_label);
    c.add_query_vertex(graphflow, 1, post_title_label);
    
    c.add_query_vertex(graphflow, 2, comment_id_label);
    c.add_query_vertex(graphflow, 3, comment_post_id_label);
    c.add_query_vertex(graphflow, 4, comment_body_label);
    
    c.add_query_vertex(graphflow, 5, tag_id_label);
    c.add_query_vertex(graphflow, 6, tag_post_id_label);
    c.add_query_vertex(graphflow, 7, tag_value_label);
    
    c.add_query_edge(graphflow, 0, 1, 0);
    c.add_query_edge(graphflow, 0, 2, 0);
    c.add_query_edge(graphflow, 0, 3, 0);
    c.add_query_edge(graphflow, 2, 3, 0);
    c.add_query_edge(graphflow, 2, 4, 0);
    c.add_query_edge(graphflow, 0, 6, 0);
    c.add_query_edge(graphflow, 5, 6, 0);
    c.add_query_edge(graphflow, 5, 7, 0);

    c.init_query(graphflow);

    var string_storage_delta = try StringStorage(9000).init(alloc);
    const post_id_value0 = try string_storage_delta.add("PostId:session0:post0");
    const post_title_value0 = try string_storage_delta.add("PostTitle:session0:post0:title00");

    c.add_vertex(graphflow, post_id_value0, post_id_label);
    c.add_vertex(graphflow, post_title_value0, post_title_label);
    c.add_edge(graphflow, post_id_value0, post_title_value0, 0);

    // const comment_id_value1 = try string_storage_delta.add("CommentId:session0:post0:id1");
    // const comment_title_value1 = try string_storage_delta.add("CommentId:session0:post0:id1:titleval1");
    // const comment_body_value1 = try string_storage_delta.add("CommentId:session0:post0:id1:bodyval1");

    // c.add_vertex(graphflow, comment_id_value1, comment_id_label);
    // c.add_vertex(graphflow, comment_title_value1, comment_title_label);
    // c.add_vertex(graphflow, comment_body_value1, comment_body_label);
    // c.add_edge(graphflow, comment_id_value1, comment_title_value1, 0);
    // c.add_edge(graphflow, comment_id_value1, comment_body_value1, 0);

    // // c.add_vertex(graphflow, 10, 0);
    // // c.add_vertex(graphflow, 11, 0);
    // // c.add_vertex(graphflow, 12, 0);
    // // c.add_edge(graphflow, 10, 11, 0);
    // // c.add_edge(graphflow, 10, 12, 0);
    // // c.add_edge(graphflow, 12, 11, 0);

    try printMatchesAndReset(graphflow, &string_storage_query, &string_storage_delta);

    // c.remove_edge(graphflow, comment_id_value0, comment_title_value0, 0);
    
    // try printMatchesAndReset(graphflow, &string_storage_query, &string_storage_delta);
}
