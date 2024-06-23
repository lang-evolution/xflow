// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;

const RapidFlow = @This();

pub const Vertex = struct { u32, u32 };
pub const Edge = struct { u32, u32 };

pub const Query = struct {
    vertices: std.ArrayList(Vertex),
    edges: std.ArrayList(Edge),
};

pub fn init(allocator: std.mem.Allocator, query: Query) void {

    // build global index

    _ = allocator;
    _ = query;
}

test "Simple Query" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var vertices = std.ArrayList(Vertex).init(alloc);
    try vertices.appendSlice(&.{
        .{ 0, 0 },
        .{ 1, 1 },
        .{ 2, 2 },
    });

    var edges = std.ArrayList(Edge).init(alloc);
    try edges.appendSlice(&.{
        .{ 0, 1 },
        .{ 0, 2 },
    });

    try std.testing.expect(false);
}
