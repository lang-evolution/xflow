// Copies https://www.vldb.org/pvldb/vol15/p2415-sun.pdf
// https://github.com/xflow-systems/RapidFlow
const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;
const Bliss = @import("./bliss.zig").Bliss;

pub const Limits = struct {
    max_store_edges: u32,
    max_store_vertices: u32,
    max_delta_edges: u32,
    max_delta_vertices: u32,
    max_query_edges: u32,
    max_query_vertices: u32,
    max_outputs: u32,
    max_candidate_set_items: u32,
    max_candidate_neighbors: u32,
    max_automorphism_groups: u32,
    max_auto_set_items: u32,
    max_auto_set_groups: u32,
};

pub const Vertex = struct { value: u32, label: u32 };
pub const Edge = struct { left_vertex: u32, right_vertex: u32 };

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

    pub fn format(self: @This(), comptime fmt: []const u8, options: std.fmt.FormatOptions, writer: anytype) !void {
        _ = fmt;
        _ = options;

        try writer.print("CandidateNeighbor - vertices - set: {}, item: {}, top: {}, bottom: {}\n", .{ self.set_vertex, self.item_vertex, self.top_vertex, self.bottom_vertex });
    }
};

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

                pub fn initWith(alloc: std.mem.Allocator, edges: []const struct { u32, u32 }, vertices: []const struct { u32, u32 }) !@This() {
                    var graph = try @This().init(alloc);
                    for (edges) |edge| {
                        try graph.edges.append(.{ .left_vertex = edge[0], .right_vertex = edge[1] });
                    }
                    for (vertices) |vertex| {
                        try graph.vertices.append(.{ .value = vertex[0], .label = vertex[1] });
                    }
                    return graph;
                }
            };
        }

        pub const Query = Graph(limits.max_query_edges, limits.max_query_vertices);
        pub const Store = Graph(limits.max_store_edges, limits.max_store_vertices);
        pub const Delta = Graph(limits.max_delta_edges, limits.max_delta_vertices);
        pub const Output = DoubleSlice(EdgeGroup, limits.max_outputs);
        pub const CandidateSets = DoubleSlice(CandidateSetItem, limits.max_candidate_set_items);
        pub const CandidateNeighbors = DoubleSlice(CandidateNeighbor, limits.max_candidate_neighbors);
        pub const AutomorphismGroup = DoubleSlice(u32, limits.max_query_vertices);
        pub const AutomorphismGroups = DoubleSlice(AutomorphismGroup, limits.max_automorphism_groups);
        pub const SelectedEdges = DoubleSlice(bool, limits.max_query_edges);

        pub const Autoset = struct {
            edge: Edge,
            automorphism_group: AutomorphismGroup,

            pub fn format(self: @This(), comptime fmt: []const u8, options: std.fmt.FormatOptions, writer: anytype) !void {
                _ = fmt;
                _ = options;

                try writer.print("Autoset - edge: {} - {}\n", .{ self.edge.left_vertex, self.edge.right_vertex });
            }
        };

        pub const AutosetGroup = DoubleSlice(Autoset, limits.max_auto_set_items);
        pub const AutosetGroups = DoubleSlice(AutosetGroup, limits.max_auto_set_groups);

        pub const Operation = enum { add, remove };

        const Self = @This();

        query: Query,
        store: Store,
        delta: Delta,
        output: Output,
        candidate_sets: CandidateSets,
        candidate_neighbors: CandidateNeighbors,
        automorphism_groups: AutomorphismGroups,
        autoset_groups: AutosetGroups,
        selected_edges: SelectedEdges,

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

        fn generateAutoset(self: *Self) !void {
            try Bliss(limits.max_query_edges, limits.max_query_vertices, limits.max_automorphism_groups)
                .findAutomorphisms(self.query.vertices.used, self.query.edges, &self.automorphism_groups);

            self.autoset_groups.reset();
            for (self.selected_edges.buffer) |*selected_edge| {
                selected_edge.* = false;
            }

            for (self.query.edges.slicedBuffer(), 0..) |query_edge, edge_index| {
                if (!self.selected_edges.buffer[edge_index]) {
                    var autoset_group = try self.autoset_groups.create();
                    autoset_group.reset();

                    for (self.automorphism_groups.slicedBuffer()) |automorphism_group| {
                        const mapping_left = automorphism_group.buffer[query_edge.left_vertex];
                        const mapping_right = automorphism_group.buffer[query_edge.right_vertex];

                        const mapped_edge = Edge{ .left_vertex = mapping_left, .right_vertex = mapping_right };

                        for (self.query.edges.slicedBuffer(), 0..) |find_edge, find_edge_index| {
                            if (std.meta.eql(mapped_edge, find_edge)) {
                                if (!self.selected_edges.buffer[find_edge_index]) {
                                    try autoset_group.append(.{ .edge = find_edge, .automorphism_group = automorphism_group });
                                    self.selected_edges.buffer[find_edge_index] = true;
                                }
                            }
                        }
                    }
                }
            }
        }

        fn updateGlobalIndex(self: *Self, operation: Operation, edge: Edge) !void {
            const edge_orders: []const Edge = &.{ edge, .{ .left_vertex = edge.right_vertex, .right_vertex = edge.left_vertex } };

            for (self.query.edges.slicedBuffer()) |query_edge| {
                for (edge_orders) |order_edge| {
                    var left_match = false;
                    var right_match = false;

                    for (self.candidate_sets.slicedBuffer()) |candidate_set| {
                        if (candidate_set.set_vertex == query_edge.left_vertex and candidate_set.item_vertex == order_edge.left_vertex) {
                            left_match = true;
                        }

                        if (candidate_set.set_vertex == query_edge.right_vertex and candidate_set.item_vertex == order_edge.right_vertex) {
                            right_match = true;
                        }
                    }

                    if (left_match and right_match) {
                        try self.candidate_neighbors.append(.{
                            .set_vertex = order_edge.left_vertex,
                            .item_vertex = order_edge.right_vertex,
                            .top_vertex = query_edge.left_vertex,
                            .bottom_vertex = query_edge.right_vertex,
                        });
                        
                        try self.candidate_neighbors.append(.{
                            .set_vertex = order_edge.right_vertex,
                            .item_vertex = order_edge.left_vertex,
                            .top_vertex = query_edge.right_vertex,
                            .bottom_vertex = query_edge.left_vertex,
                        });
                    }
                }
            }

            _ = operation;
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
            try self.generateAutoset();
        }

        pub fn init(alloc: std.mem.Allocator) !Self {
            const automorphism_groups = try AutomorphismGroups.alloc(alloc);
            for (automorphism_groups.buffer) |*automorphism_group| {
                automorphism_group.* = try AutomorphismGroup.alloc(alloc);
            }

            const autoset_groups = try AutosetGroups.alloc(alloc);
            for (autoset_groups.buffer) |*autoset_group| {
                autoset_group.* = try AutosetGroup.alloc(alloc);
            }

            return .{
                .query = try Query.init(alloc),
                .store = try Store.init(alloc),
                .delta = try Delta.init(alloc),
                .output = try Output.alloc(alloc),
                .candidate_sets = try CandidateSets.alloc(alloc),
                .candidate_neighbors = try CandidateNeighbors.alloc(alloc),
                .automorphism_groups = automorphism_groups,
                .autoset_groups = autoset_groups,
                .selected_edges = try SelectedEdges.alloc(alloc),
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
    .max_candidate_set_items = 9000,
    .max_candidate_neighbors = 9000,
    .max_automorphism_groups = 9000,
    .max_auto_set_items = 9000,
    .max_auto_set_groups = 9000,
};

test "GenerateAutoset" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const RapidFlowInst = RapidFlow(test_limits);

    var rapid_flow = try RapidFlowInst.init(alloc);

    const query = try RapidFlowInst.Query.initWith(alloc, &.{
        .{ 0, 1 },
        .{ 1, 2 },
        .{ 2, 3 },
        .{ 3, 0 },
        .{ 1, 3 },
        .{ 1, 4 },
    }, &.{
        .{ 0, 0 },
        .{ 1, 1 },
        .{ 2, 2 },
        .{ 3, 3 },
        .{ 4, 4 },
    });
    rapid_flow.query = query;

    try rapid_flow.generateAutoset();

    // std.debug.print("{}", .{rapid_flow.autoset_groups});

    // for (rapid_flow.autoset_groups.slicedBuffer(), 0..) |autoset_group, autoset_group_index| {
    //     for (autoset_group.slicedBuffer(), 0..) |autoset, autoset_index| {
    //         std.debug.print("{} - {}, edges: {}\n", .{autoset_group_index, autoset_index, autoset.edge});
    //     }
    // }
}

test "BuildGlobalIndex" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const RapidFlowInst = RapidFlow(test_limits);

    var rapid_flow = try RapidFlowInst.init(alloc);

    const query = try RapidFlowInst.Query.initWith(alloc, &.{
        .{ 0, 1 },
        .{ 1, 2 },
        .{ 2, 3 },
        .{ 3, 0 },
        .{ 1, 3 },
        .{ 1, 4 },
    }, &.{
        .{ 0, 0 },
        .{ 1, 1 },
        .{ 2, 2 },
        .{ 3, 3 },
        .{ 4, 4 },
    });
    rapid_flow.query = query;

    const store = try RapidFlowInst.Store.initWith(alloc, &.{
        .{ 0, 1 },
        .{ 1, 2 },
        .{ 2, 3 },
        .{ 3, 0 },
        .{ 1, 3 },
        .{ 1, 4 },
    }, &.{
        .{ 0, 0 },
        .{ 1, 1 },
        .{ 2, 2 },
        .{ 3, 3 },
        .{ 4, 4 },
    });
    rapid_flow.store = store;

    try rapid_flow.buildGlobalIndex();

    // std.debug.print("{}", .{rapid_flow.candidate_neighbors});
}

test "Simple Query" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var rapid_flow = try RapidFlow(test_limits).init(alloc);
    try rapid_flow.query.edges.append(.{ .left_vertex = 0, .right_vertex = 1 });
    try rapid_flow.query.edges.append(.{ .left_vertex = 1, .right_vertex = 2 });
    try rapid_flow.query.edges.append(.{ .left_vertex = 2, .right_vertex = 3 });
    try rapid_flow.query.edges.append(.{ .left_vertex = 3, .right_vertex = 0 });
    try rapid_flow.query.edges.append(.{ .left_vertex = 1, .right_vertex = 3 });
    try rapid_flow.query.edges.append(.{ .left_vertex = 1, .right_vertex = 4 });
    try rapid_flow.query.vertices.append(.{ .value = 0, .label = 0 });
    try rapid_flow.query.vertices.append(.{ .value = 1, .label = 1 });
    try rapid_flow.query.vertices.append(.{ .value = 2, .label = 2 });
    try rapid_flow.query.vertices.append(.{ .value = 3, .label = 3 });
    try rapid_flow.query.vertices.append(.{ .value = 4, .label = 4 });

    try rapid_flow.offlineSetup();

    try rapid_flow.modifyGraph(.add);
}
