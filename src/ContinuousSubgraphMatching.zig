const std = @import("std");
const testing = std.testing;
const c = @cImport({
    @cInclude("ContinuousSubgraphMatching.h");
});

test "Continuous Subgraph Matching" {
    const graphflow: *c.GraphflowInstance = c.graphflow_new() orelse return error.GraphflowInitFailed;
    
    c.add_query_vertex(graphflow, 0, 0);
    c.add_query_vertex(graphflow, 1, 0);
    c.add_query_vertex(graphflow, 2, 1);
    c.add_query_edge(graphflow, 0, 1, 0);
    c.add_query_edge(graphflow, 0, 2, 1);
    c.add_query_edge(graphflow, 2, 1, 2);

    c.init_query(graphflow);

    c.add_vertex(graphflow, 0, 0);
    c.add_vertex(graphflow, 1, 0);
    c.add_vertex(graphflow, 2, 1);
    c.add_edge(graphflow, 0, 1, 0);
    c.add_edge(graphflow, 0, 2, 1);
    c.add_edge(graphflow, 2, 1, 2);
    // try testing.expectEqual(c.graphflow_inner(graphflow), 1234);
}
