// finds automorphisms in graphs
// https://users.aalto.fi/~tjunttil/bliss/definitions.html
const std = @import("std");
const testing = std.testing;
const RapidFlow = @import("./RapidFlow.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const c = @cImport({
    @cInclude("bliss_C.h");
});

pub fn Bliss(max_edges: u32, max_vertices: u32, max_automorphism_groups: u32) type {
    return struct {
        const Edges = DoubleSlice(RapidFlow.Edge, max_edges);
        const AutomorphismGroup = DoubleSlice(u32, max_vertices);
        const AutomorphismGroups = DoubleSlice(AutomorphismGroup, max_automorphism_groups);

        pub fn handle_automorphism(a: ?*anyopaque, count: c_uint, arr: [*c]const c_uint) callconv(.C) void {
            var automorphism_groups: *AutomorphismGroups = @ptrCast(@alignCast(a));
            var automorphism_group = automorphism_groups.create() catch @panic("not enough autmorphism groups");
            
            for (0..count) |index| {
                automorphism_group.append(arr[index]) catch @panic("too many vertices in automorphism group");
            }
        }

        pub fn findAutomorphisms(vertex_count: u32, edges: Edges, automorphism_groups: *AutomorphismGroups) !void {
            automorphism_groups.reset();
            const graph = c.bliss_new(vertex_count) orelse return error.BlissCreateGraphFailed;
            var stats: c.BlissStats = .{};

            for (edges.slicedBuffer()) |edge| {
                c.bliss_add_edge(graph, edge.left_vertex, edge.right_vertex);
            }

            c.bliss_find_automorphisms(graph, handle_automorphism, automorphism_groups, &stats);
        }
    };
}

test "Subgraph Isomorphisms" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const max_edges = 9000;
    const max_vertices = 9000;
    const max_automorphism_groups = 9000;
    const vertex_count = 5;

    const AutomorphismGroup = DoubleSlice(u32, max_vertices);

    var edges = try DoubleSlice(RapidFlow.Edge, max_edges).alloc(alloc);
    var automorphism_groups = try DoubleSlice(AutomorphismGroup, max_automorphism_groups).alloc(alloc);
    for (automorphism_groups.buffer) |*automorphism_group| {
       automorphism_group.* = try AutomorphismGroup.alloc(alloc); 
    }
    
    try edges.append(.{ .left_vertex = 0, .right_vertex = 1 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 2 });
    try edges.append(.{ .left_vertex = 2, .right_vertex = 3 });
    try edges.append(.{ .left_vertex = 3, .right_vertex = 0 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 3 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 4 });

    const bliss = Bliss(max_edges, max_vertices, max_automorphism_groups);
    try bliss.findAutomorphisms(vertex_count, edges, &automorphism_groups);

    // for (automorphism_groups.slicedBuffer(), 0..) |automorphism_group, automorphism_group_index| {
    //     for (automorphism_group.slicedBuffer()) |vertex| {
    //         std.debug.print("amg ({}): {}\n", .{automorphism_group_index, vertex});
    //     }
    // }

    var expected_automorphism_groups = try DoubleSlice(AutomorphismGroup, max_automorphism_groups).alloc(alloc);
    for (expected_automorphism_groups.buffer) |*automorphism_group| {
       automorphism_group.* = try AutomorphismGroup.alloc(alloc); 
    }

    var automorphism_group = try expected_automorphism_groups.create();
    try automorphism_group.append(2);
    try automorphism_group.append(1);
    try automorphism_group.append(0);
    try automorphism_group.append(3);
    try automorphism_group.append(4);

    try testing.expectEqualDeep(expected_automorphism_groups.slicedBuffer(), automorphism_groups.slicedBuffer());
}
