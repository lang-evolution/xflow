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
    max_candidate_neighbors: u32,
    max_automorphisms: u32,
};

fn factorial(n: u32) u32 {
    var result: u32 = 1;
    var i: u32 = 1;

    while (i <= n) : (i += 1)
        result *= i;

    return result;
}

// https://en.wikipedia.org/wiki/Heap%27s_algorithm
fn permutations(stack_state: anytype, inputs: anytype, outputs: anytype) !void {
    for (0..inputs.buffer.len) |input_index| {
        stack_state.buffer[input_index] = 0;
    }

    try outputs.appendDoubleSlice(inputs);

    var i: u32 = 1;
    while (i < inputs.buffer.len) {
        if (stack_state.buffer[i] < i) {
            if (i % 2 == 0) {
                // swap
                const tmp = inputs.buffer[0];
                inputs.buffer[0] = inputs.buffer[i];
                inputs.buffer[i] = tmp;
            } else {
                // swap
                const tmp = inputs.buffer[stack_state.buffer[i]];
                inputs.buffer[stack_state.buffer[i]] = inputs.buffer[i];
                inputs.buffer[i] = tmp;
            }
            try outputs.appendDoubleSlice(inputs);
            stack_state.buffer[i] += 1;
            i = 1;
        } else {
            stack_state.buffer[i] = 0;
            i += 1;
        }
    }
}

test "Permutations" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const Inputs = DoubleSlice(u32, 3);
    const Outputs = DoubleSlice(Inputs, comptime factorial(Inputs.max_used));
    const StackState = Inputs;

    const stack_state = try StackState.alloc(alloc);

    var inputs = try Inputs.alloc(alloc);
    try inputs.append(3);
    try inputs.append(2);
    try inputs.append(1);

    var outputs = try Outputs.alloc(alloc);
    for (outputs.buffer) |*item| {
        item.* = try Inputs.alloc(alloc);
    }

    try permutations(stack_state, inputs, &outputs);

    for (outputs.slicedBuffer()) |output| {
        std.debug.print("output: {}\n", .{output});
    }
}

pub const Vertex = struct { value: u32, label: u32 };
pub const Edge = struct { left_vertex: u32, right_vertex: u32 };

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

        pub const CandidateSetItem = struct {
            set_vertex: u32,
            item_vertex: u32,
        };

        pub const CandidateNeighbor = struct {
            set_vertex: u32,
            item_vertex: u32,
            top_vertex: u32,
            bottom_vertex: u32,
        };

        pub const Automorphism = struct {
            group: u32,
            vertex_in: u32,
            vertex_out: u32,
        };

        pub const Query = Graph(limits.max_query_edges, limits.max_query_vertices);
        pub const Store = Graph(limits.max_store_edges, limits.max_store_vertices);
        pub const Delta = Graph(limits.max_delta_edges, limits.max_delta_vertices);
        pub const Output = DoubleSlice(EdgeGroup, limits.max_outputs);
        pub const AutoSets = DoubleSlice(EdgeGroup, limits.max_auto_set_items);
        pub const CandidateSets = DoubleSlice(CandidateSetItem, limits.max_candidate_set_items);
        pub const CandidateNeighbors = DoubleSlice(CandidateNeighbor, limits.max_candidate_neighbors);
        pub const Automorphisms = DoubleSlice(Automorphism, limits.max_automorphisms);
        pub const Permutations = DoubleSlice(u32, factorial(limits.max_query_vertices));
        pub const PermutationStack = DoubleSlice(u32, limits.max_query_vertices);

        pub const Operation = enum { add, remove };

        const Self = @This();

        query: Query,
        store: Store,
        delta: Delta,
        output: Output,
        candidate_sets: CandidateSets,
        candidate_neighbors: CandidateNeighbors,
        automorphisms: Automorphisms,

        fn neighborsWithLabel(label: u32, vertex: Vertex, graph: anytype) !u32 {
            var neighbors_with_label: u32 = 0;
            for (graph.edges.slicedBuffer()) |edge| {
                var neighbor: ?u32 = null;

                if (edge.left_vertex == vertex.value) {
                    neighbor = edge.right_vertex;
                } else if (edge.right_vertex == vertex.value) {
                    neighbor = edge.left_vertex;
                }

                if (neighbor) |inner_neighbor| {
                    var neighbor_label: ?u32 = null;
                    for (graph.vertices.slicedBuffer()) |neighbor_vertex| {
                        if (neighbor_vertex.value == inner_neighbor) {
                            neighbor_label = neighbor_vertex.label;
                        }
                    }

                    if (neighbor_label) |inner_neighbor_label| {
                        if (label == inner_neighbor_label) {
                            neighbors_with_label += 1;
                        }
                    }
                } else {
                    return error.EdgeWithoutVertex;
                }
            }

            return neighbors_with_label;
        }

        fn lowerNeighborLabelFrequency(self: *Self, query_vertex: Vertex, store_vertex: Vertex) !bool {

            // find the neighbors of query_vertex
            // get their labels

            for (self.query.edges.slicedBuffer()) |query_edge| {
                var neighbor: ?u32 = null;

                if (query_edge.left_vertex == query_vertex.value) {
                    neighbor = query_edge.right_vertex;
                } else if (query_edge.right_vertex == query_vertex.value) {
                    neighbor = query_edge.left_vertex;
                }

                if (neighbor) |inner_neighbor| {
                    var neighbor_label: ?u32 = null;
                    for (self.query.vertices.slicedBuffer()) |neighbor_query_vertex| {
                        if (neighbor_query_vertex.value == inner_neighbor) {
                            neighbor_label = neighbor_query_vertex.label;
                        }
                    }

                    if (neighbor_label) |inner_neighbor_label| {

                        // get the cardinality of query_vertex's neighbors with this label
                        const query_vertex_neighbors_with_label: u32 =
                            try neighborsWithLabel(inner_neighbor_label, query_vertex, &self.query);

                        // get the cardinality of store_vertex's neighbors with this label

                        const store_vertex_neighbors_with_label: u32 =
                            try neighborsWithLabel(inner_neighbor_label, store_vertex, &self.store);

                        // return whether the first cardinality is less than or equal to the second
                        if (!(query_vertex_neighbors_with_label <= store_vertex_neighbors_with_label)) {
                            return false;
                        }
                    } else {
                        return error.EdgeWithoutVertex;
                    }
                }
            }

            // for the labels (LABEL) of the neighbors of left_vertex
            // check that the cardinality of the set of left_vertex's neighbors with the label LABEL
            // is less than the cardinality of the set of right_vertex's neighbors with the label LABEL

            return true;
        }

        fn buildGlobalIndex(self: *Self) !void {
            for (self.query.vertices.slicedBuffer()) |query_vertex| {
                for (self.store.vertices.slicedBuffer()) |store_vertex| {
                    if (query_vertex.label == store_vertex.label and
                        try self.lowerNeighborLabelFrequency(query_vertex, store_vertex))
                    {
                        try self.candidate_sets.append(.{ .set_vertex = query_vertex.value, .item_vertex = store_vertex.value });
                    }
                }
            }

            for (self.query.edges.slicedBuffer()) |query_edge| {
                for (self.candidate_sets.slicedBuffer()) |candidate_set| {
                    if (candidate_set.set_vertex == query_edge.left_vertex) {
                        for (self.store.edges.slicedBuffer()) |edge| {
                            var neighbor: ?u32 = null;

                            if (edge.left_vertex == candidate_set.item_vertex) {
                                neighbor = edge.right_vertex;
                            } else if (edge.right_vertex == candidate_set.item_vertex) {
                                neighbor = edge.left_vertex;
                            }

                            if (neighbor) |inner_neighbor| {
                                for (self.candidate_sets.slicedBuffer()) |inner_candidate_set| {
                                    if (inner_neighbor == inner_candidate_set.set_vertex) {
                                        try self.candidate_neighbors.append(.{
                                            .set_vertex = candidate_set.item_vertex,
                                            .item_vertex = inner_neighbor,
                                            .top_vertex = query_edge.left_vertex,
                                            .bottom_vertex = query_edge.right_vertex,
                                        });
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        fn findAutomorphisms(self: *Self) !void {
            self.automorphisms.reset();

            for (self.query.vertices.slicedBuffer()) |vertex| {
                _ = vertex;
            }
        }

        fn generateAutoSet(self: *Self) !void {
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
            try self.buildGlobalIndex();
            try self.generateAutoSet();
        }

        pub fn init(alloc: std.mem.Allocator) !Self {
            return .{
                .query = try Query.init(alloc),
                .store = try Store.init(alloc),
                .delta = try Delta.init(alloc),
                .output = try Output.alloc(alloc),
                .candidate_sets = try CandidateSets.alloc(alloc),
                .candidate_neighbors = try CandidateNeighbors.alloc(alloc),
                .automorphisms = try Automorphisms.alloc(alloc),
            };
        }
    };
}

const test_limits = Limits{
    .max_delta_edges = 9000,
    .max_delta_vertices = 9000,
    .max_query_edges = 9000,
    .max_query_vertices = 9000,
    .max_store_edges = 9000,
    .max_store_vertices = 9000,
    .max_outputs = 9000,
    .max_auto_set_items = 9000,
    .max_candidate_set_items = 9000,
    .max_candidate_neighbors = 9000,
    .max_automorphisms = 9000,
};

test "Subgraph Isomorphisms" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const RapidFlowInst = RapidFlow(test_limits);
    var rapid_flow = try RapidFlowInst.init(alloc);

    try rapid_flow.store.edges.append(.{ .left_vertex = 0, .right_vertex = 1 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 1, .right_vertex = 2 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 2, .right_vertex = 3 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 3, .right_vertex = 0 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 1, .right_vertex = 3 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 1, .right_vertex = 4 });

    for (0..6) |vertex| {
        try rapid_flow.store.vertices.append(.{ .value = @intCast(vertex), .label = @intCast(vertex) });
    }

    try rapid_flow.findAutomorphisms();

    const expected_automorphisms: []const RapidFlowInst.Automorphism = &.{
        .{ .group = 0, .vertex_in = 0, .vertex_out = 0 },
        .{ .group = 0, .vertex_in = 1, .vertex_out = 1 },
        .{ .group = 0, .vertex_in = 2, .vertex_out = 2 },
        .{ .group = 0, .vertex_in = 3, .vertex_out = 3 },
        .{ .group = 0, .vertex_in = 4, .vertex_out = 4 },

        .{ .group = 1, .vertex_in = 0, .vertex_out = 2 },
        .{ .group = 1, .vertex_in = 1, .vertex_out = 1 },
        .{ .group = 1, .vertex_in = 2, .vertex_out = 0 },
        .{ .group = 1, .vertex_in = 3, .vertex_out = 3 },
        .{ .group = 1, .vertex_in = 4, .vertex_out = 4 },
    };

    _ = expected_automorphisms;

    // try testing.expectEqualDeep(expected_automorphisms, rapid_flow.automorphisms.slicedBuffer());
}

test "Simple Query" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var rapid_flow = try RapidFlow(test_limits).init(alloc);
    try rapid_flow.store.edges.append(.{ .left_vertex = 0, .right_vertex = 1 });
    try rapid_flow.store.edges.append(.{ .left_vertex = 0, .right_vertex = 2 });
    try rapid_flow.store.vertices.append(.{ .value = 0, .label = 0 });
    try rapid_flow.store.vertices.append(.{ .value = 1, .label = 1 });
    try rapid_flow.store.vertices.append(.{ .value = 2, .label = 2 });

    try rapid_flow.offlineSetup();

    try rapid_flow.modifyGraph(.add);
}
