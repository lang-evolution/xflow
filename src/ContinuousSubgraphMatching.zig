const std = @import("std");
const testing = std.testing;
const c = @cImport({
    @cInclude("ContinuousSubgraphMatching.h");
});

test "Continuous Subgraph Matching" {
   try testing.expectEqual(c.returnZero(), 0); 
}
