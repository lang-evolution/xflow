// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;

pub const Vertex = struct { u32, u32 };
pub const Edge = struct { u32, u32 };

pub const Query = struct {
    vertices: std.ArrayList(Vertex),
    edges: std.ArrayList(Edge),
};

pub const Graph = struct {
    vertices: std.ArrayList(Vertex),
    edges: std.ArrayList(Edge),
};

pub const Operation = enum { add, remove };

pub const GlobalIndex = struct {};

const RapidFlow = @This();

query: Query,
graph: Graph,
global_index: GlobalIndex,

fn buildGlobalIndex(self: *RapidFlow) void {
    _ = self;
}

fn generateAutoSet(self: *RapidFlow) void {
    _ = self;
}

fn updateGlobalIndex(self: *RapidFlow, operation: Operation) void {
    _ = self;
    _ = operation;
}

fn modifyGraph(self: *RapidFlow, operation: Operation, delta_graph: Graph) void {
        _ = delta_graph;
    if (operation == .add) {
        // todo - add delta_graph to self.graph
        self.updateGlobalIndex(.add);
        // self.findIncrementalMatch(
    } else {
        // todo - remove delta_graph from self.graph
    }
}

pub fn init(allocator: std.mem.Allocator, query: Query, graph: Graph) RapidFlow {
    _ = allocator;

    var rapid_flow = RapidFlow{
        .query = query,
        .graph = graph,
        .global_index = .{},
    };

    rapid_flow.buildGlobalIndex();
    rapid_flow.generateAutoSet();

    return rapid_flow;
}

test "Simple Query" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const query = query: {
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
        break :query Query{
            .vertices = vertices,
            .edges = edges,
        };
    };

    const graph = graph: {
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
        break :graph Graph{
            .vertices = vertices,
            .edges = edges,
        };
    };

    var rapid_flow = init(
        alloc,
        query,
        graph,
    );

    const modify_graph = graph: {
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
        break :graph Graph{
            .vertices = vertices,
            .edges = edges,
        };
    };

    rapid_flow.modifyGraph(.add, modify_graph);

    try std.testing.expect(true);
}
