const std = @import("std");
const testing = std.testing;
const RapidFlow = @import("./RapidFlow.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const c = @cImport({
    @cInclude("bliss_C.h");
});

const Bliss = @This();

pub fn findAutomorphisms(self: *Bliss, edges: anytype, automorphisms: anytype) !void {
    _ = self;
    _ = edges;
    _ = automorphisms;
}

pub fn init(alloc: std.mem.Allocator) !Bliss {
    const graph = c.bliss_new(32);
    _ = graph;
    _ = alloc;
    return .{};
}

test "Subgraph Isomorphisms" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var edges = try DoubleSlice(RapidFlow.Edge, 9000).alloc(alloc);
    var automorphisms = try DoubleSlice(RapidFlow.Automorphism, 9000).alloc(alloc);

    try edges.append(.{ .left_vertex = 0, .right_vertex = 1 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 2 });
    try edges.append(.{ .left_vertex = 2, .right_vertex = 3 });
    try edges.append(.{ .left_vertex = 3, .right_vertex = 0 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 3 });
    try edges.append(.{ .left_vertex = 1, .right_vertex = 4 });

    var bliss = try init(alloc);
    try bliss.findAutomorphisms(edges, &automorphisms);

    // try rapid_flow.findAutomorphisms();

    // const expected_automorphisms: []const RapidFlowInst.Automorphism = &.{
    //     .{ .group = 0, .vertex_in = 0, .vertex_out = 0 },
    //     .{ .group = 0, .vertex_in = 1, .vertex_out = 1 },
    //     .{ .group = 0, .vertex_in = 2, .vertex_out = 2 },
    //     .{ .group = 0, .vertex_in = 3, .vertex_out = 3 },
    //     .{ .group = 0, .vertex_in = 4, .vertex_out = 4 },

    //     .{ .group = 1, .vertex_in = 0, .vertex_out = 2 },
    //     .{ .group = 1, .vertex_in = 1, .vertex_out = 1 },
    //     .{ .group = 1, .vertex_in = 2, .vertex_out = 0 },
    //     .{ .group = 1, .vertex_in = 3, .vertex_out = 3 },
    //     .{ .group = 1, .vertex_in = 4, .vertex_out = 4 },
    // };

    // _ = expected_automorphisms;

    // // try testing.expectEqualDeep(expected_automorphisms, rapid_flow.automorphisms.slicedBuffer());
}
