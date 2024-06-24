// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

pub const Limits = struct {
    max_edges: u32,
    max_verts: u32,
    max_delta_edges: u32,
    max_delta_verts: u32,
    max_query_verts: u32,
    max_query_edges: u32,
};

pub const Vertex = struct { u32, u32 };
pub const Edge = struct { u32, u32 };

pub fn RapidFlow(limits: Limits) type {
    return struct {
        pub const Query = struct {
            pub const Vertices = DoubleSlice(Vertex, limits.max_query_verts);
            pub const Edges = DoubleSlice(Edge, limits.max_query_edges);

            vertices: Vertices,
            edges: Edges,
        };

        pub const Graph = struct {
            pub const Vertices = DoubleSlice(Vertex, limits.max_verts);
            pub const Edges = DoubleSlice(Edge, limits.max_edges);

            vertices: Vertices,
            edges: Edges,
        };

        pub const DeltaGraph = struct {
            vertices: DoubleSlice(Vertex, limits.max_delta_verts),
            edges: DoubleSlice(Edge, limits.max_delta_edges),
        };

        pub const Operation = enum { add, remove };

        pub const GlobalIndex = struct {};

        const Self = @This();

        query: Query,
        graph: Graph,
        global_index: GlobalIndex,

        fn buildGlobalIndex(self: *Self) void {
            _ = self;
        }

        fn generateAutoSet(self: *Self) void {
            _ = self;
        }

        fn updateGlobalIndex(self: *Self, operation: Operation, edge: Edge) !void {
            _ = self;
            _ = operation;
            _ = edge;
        }

        fn findIncrementalMatch(self: *Self, edge: Edge) !void {
            _ = self;
            _ = edge;
        }

        fn modifyGraph(self: *Self, operation: Operation, delta_graph: DeltaGraph) !void {
            for (delta_graph.edges.items) |edge| {
                if (operation == .add) {
                    try self.graph.edges.append(edge);
                    try self.updateGlobalIndex(.add, edge);
                    try self.findIncrementalMatch(edge);
                } else {
                    // todo - remove delta_graph from self.graph
                }
            }
        }

        pub fn offlineSetup(self: *Self) !void {
            self.buildGlobalIndex();
            self.generateAutoSet();
        }

        pub fn init(allocator: std.mem.Allocator) Self {
            return .{
                .query = .{},
                .graph = graph,
                .global_index = .{},
            };
        }
    };
}

test "Simple Query" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const limits = Limits{
        .max_delta_edges = 9000,
        .max_delta_verts = 9000,
        .max_query_edges = 9000,
        .max_query_verts = 9000,
        .max_edges = 9000,
        .max_verts = 9000,
    };

    const RapidFlowInst = RapidFlow(limits);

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
        break :query .{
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
        break :graph .{
            .vertices = vertices,
            .edges = edges,
        };
    };

    var rapid_flow = RapidFlowInst.init(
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
        break :graph .{
            .vertices = vertices,
            .edges = edges,
        };
    };

    try rapid_flow.modifyGraph(.add, modify_graph);

    try std.testing.expect(true);
}
