const std = @import("std");
const testing = std.testing;
const c = @cImport({
    @cInclude("ContinuousSubgraphMatching.h");
});

test "Continuous Subgraph Matching" {
    const graphflow: *c.GraphflowInstance = c.graphflow_new() orelse return error.GraphflowInitFailed;
   try testing.expectEqual(c.graphflow_inner(graphflow), 1234); 
}
