// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

pub const Limits = struct {
    max_store_edges: u32,
    max_store_verts: u32,
    max_delta_edges: u32,
    max_delta_verts: u32,
    max_query_verts: u32,
    max_query_edges: u32,
};

pub const Vertex = struct { u32, u32 };
pub const Edge = struct { u32, u32 };

pub fn RapidFlow(limits: Limits) type {
    return struct {
        pub fn initGraph(comptime T: type, alloc: std.mem.Allocator) T {
            return .{
                .vertices = T.Vertices.alloc(alloc),
                .edges = T.Edges.alloc(alloc),
            };
        }

        pub fn Graph(max_edges: u32, max_verts: u32) type {
            return struct {
                pub const Vertices = DoubleSlice(Vertex, max_verts);
                pub const Edges = DoubleSlice(Edge, max_edges);

                vertices: Vertices,
                edges: Edges,

                pub fn init(alloc: std.mem.Allocator) @This() {
                    return .{
                        .vertices = Vertices.alloc(alloc),
                        .edges = Edges.alloc(alloc),
                    };
                }
            };
        }

        pub const Query = Graph(limits.max_query_edges, limits.max_query_verts);
        pub const Store = Graph(limits.max_store_edges, limits.max_store_verts);
        pub const Delta = Graph(limits.max_delta_edges, limits.max_delta_verts);

        pub const Operation = enum { add, remove };

        pub const GlobalIndex = struct {};

        const Self = @This();

        query: Query,
        store: Store,
        delta: Delta,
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

        fn modifyGraph(self: *Self, operation: Operation, delta: Delta) !void {
            for (delta.edges.slicedBuffer()) |edge| {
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

        pub fn init(alloc: std.mem.Allocator) Self {
            return .{
                .query = Query.init(alloc),
                .store = Store.init(alloc),
                .delta = Delta.init(alloc),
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
        .max_store_edges = 9000,
        .max_store_verts = 9000,
    };

    var rapid_flow = RapidFlow(limits).init(alloc);
    try rapid_flow.store.edges.append(.{ 0, 1 });
    try rapid_flow.store.edges.append(.{ 0, 2 });
    try rapid_flow.store.vertices.append(.{ 0, 0 });
    try rapid_flow.store.vertices.append(.{ 1, 1 });
    try rapid_flow.store.vertices.append(.{ 2, 2 });

    try rapid_flow.modifyGraph(.add, modify_graph);

    try std.testing.expect(true);
}
