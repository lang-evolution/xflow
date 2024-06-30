const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const c = @cImport({
    @cInclude("ContinuousSubgraphMatching.h");
});

pub fn ReversibleHasher(max_hashes: u32) type {
    return struct {
        pub const HashValue = struct {
            hash: c_uint,
            value: []const u8,
        };

        pub const HashValues = DoubleSlice(HashValue, max_hashes);

        hash_values: HashValues,

        pub fn init(alloc: std.mem.Allocator) !@This() {
            return .{
                .hash_values = try HashValues.alloc(alloc),
            };
        }

        pub fn hash(self: *@This(), input: []const u8) !c_uint {
            const key = [_]u8{0} ** 16;
            var sip_hash = std.hash.SipHash64(4, 8).init(&key);
            sip_hash.update(input);
            const final: c_uint = @truncate(sip_hash.finalInt());
            try self.hash_values.append(.{
                .hash = final,
                .value = input,
            });
            return final;
        }
    };
}

test "Continuous Subgraph Matching" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const graphflow: *c.GraphflowInstance = c.graphflow_new() orelse return error.GraphflowInitFailed;

    var reversible_hasher = try ReversibleHasher(9000).init(alloc);
    const comment_id_label = try reversible_hasher.hash("Comment Id");
    // const comment_title_label = try reversible_hasher.hash("Comment Title");
    // const comment_body_label = try reversible_hasher.hash("Comment Body");

    c.add_query_vertex(graphflow, 0, comment_id_label);
    c.add_query_vertex(graphflow, 1, 1);
    c.add_query_vertex(graphflow, 2, 2);
    c.add_query_edge(graphflow, 0, 1, 0);
    c.add_query_edge(graphflow, 0, 2, 0);

    c.init_query(graphflow);

    c.add_vertex(graphflow, 0, comment_id_label);
    c.add_vertex(graphflow, 1, 1);
    c.add_vertex(graphflow, 2, 2);
    c.add_edge(graphflow, 0, 1, 0);
    c.add_edge(graphflow, 0, 2, 0);
    c.add_edge(graphflow, 2, 1, 0);

    // c.add_vertex(graphflow, 10, 0);
    // c.add_vertex(graphflow, 11, 0);
    // c.add_vertex(graphflow, 12, 0);
    // c.add_edge(graphflow, 10, 11, 0);
    // c.add_edge(graphflow, 10, 12, 0);
    // c.add_edge(graphflow, 12, 11, 0);

    std.debug.print("got {} new items\n", .{c.get_num_positive_results(graphflow)});
    std.debug.print("got {} removed items\n", .{c.get_num_negative_results(graphflow)});

    c.remove_edge(graphflow, 0, 1, 0);
    std.debug.print("got {} new items\n", .{c.get_num_positive_results(graphflow)});
    std.debug.print("got {} removed items\n", .{c.get_num_negative_results(graphflow)});

    // try testing.expectEqual(c.graphflow_inner(graphflow), 1234);
}
