// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

pub const Limits = struct {
    max_store_edges: u32,
    max_store_vertices: u32,
    max_delta_edges: u32,
    max_delta_vertices: u32,
    max_query_edges: u32,
    max_query_vertices: u32,
    max_outputs: u32,
    max_auto_set_items: u32,
    max_candidate_set_items: u32,
};

pub const Vertex = struct { value: u32, label: u32 };
pub const Edge = struct { u32, u32 };

pub fn RapidFlow(limits: Limits) type {
    return struct {
        pub fn Graph(max_edges: u32, max_vertices: u32) type {
            return struct {
                pub const Vertices = DoubleSlice(Vertex, max_vertices);
                pub const Edges = DoubleSlice(Edge, max_edges);

                vertices: Vertices,
                edges: Edges,

                pub fn init(alloc: std.mem.Allocator) !@This() {
                    return .{
                        .vertices = try Vertices.alloc(alloc),
                        .edges = try Edges.alloc(alloc),
                    };
                }
            };
        }

        pub const EdgeGroup = struct {
            edge: Edge,
            group_index: u32,
        };

        pub const Query = Graph(limits.max_query_edges, limits.max_query_vertices);
        pub const Store = Graph(limits.max_store_edges, limits.max_store_vertices);
        pub const Delta = Graph(limits.max_delta_edges, limits.max_delta_vertices);
        pub const Output = DoubleSlice(EdgeGroup, limits.max_outputs);
        pub const AutoSets = DoubleSlice(EdgeGroup, limits.max_auto_set_items);
        pub const CandidateSet = DoubleSlice(u32, limits.max_candidate_set_items);

        pub const Operation = enum { add, remove };

        const Self = @This();

        query: Query,
        store: Store,
        delta: Delta,
        output: Output,
        candidate_set: CandidateSet,

        fn neighborLabelFrequency(self: *Self, left_vertex: Vertex, right_vertex: Vertex) !bool {
            // todo
            _ = self;
            _ = left_vertex;
            _ = right_vertex;

            return false;
        }

        fn buildGlobalIndex(self: *Self) void {
            for (self.query.vertices.slicedBuffer()) |query_vertex| {
                for (self.store.vertices.slicedBuffer()) |store_vertex| {
                    if (query_vertex.label == store_vertex.label and
                        self.neighborLabelFrequency(query_vertex, store_vertex))
                    {
                        self.candidate_set.append(query_vertex.value);
                    }
                }
            }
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
            self.output.reset();

            // var prev_auto_set = std.math.maxInt(u32);

            // loop over autosets
            // take the first edge in the autoset
            // create a query graph without this first edge
            // build the local index
            // if the local index contains empty candidate sets, continue
            // generate a matching order
            // enumerate over the matching order
            // combine arg edge and first autoset edge with enumerated edges
            // then dual match these with the whole autoset
            // append the dual match result to the outputs

            _ = edge;
        }

        fn modifyGraph(self: *Self, operation: Operation) !void {
            for (self.delta.edges.slicedBuffer()) |edge| {
                if (operation == .add) {
                    try self.store.edges.append(edge);
                    try self.updateGlobalIndex(.add, edge);
                    try self.findIncrementalMatch(edge);
                } else {
                    try self.findIncrementalMatch(edge);
                    _ = self.store.edges.deleteValue(edge);
                    try self.updateGlobalIndex(.remove, edge);
                }
            }
        }

        pub fn offlineSetup(self: *Self) !void {
            self.buildGlobalIndex();
            self.generateAutoSet();
        }

        pub fn init(alloc: std.mem.Allocator) !Self {
            return .{
                .query = try Query.init(alloc),
                .store = try Store.init(alloc),
                .delta = try Delta.init(alloc),
                .output = try Output.alloc(alloc),
                .candidate_set = try CandidateSet.alloc(alloc),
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
        .max_delta_vertices = 9000,
        .max_query_edges = 9000,
        .max_query_vertices = 9000,
        .max_store_edges = 9000,
        .max_store_vertices = 9000,
        .max_outputs = 9000,
        .max_auto_set_items = 9000,
        .max_candidate_set_items = 9000,
    };

    var rapid_flow = try RapidFlow(limits).init(alloc);
    try rapid_flow.store.edges.append(.{ 0, 1 });
    try rapid_flow.store.edges.append(.{ 0, 2 });
    try rapid_flow.store.vertices.append(.{ .value = 0, .label = 0 });
    try rapid_flow.store.vertices.append(.{ .value = 1, .label = 1 });
    try rapid_flow.store.vertices.append(.{ .value = 2, .label = 2 });

    try rapid_flow.modifyGraph(.add);
}
