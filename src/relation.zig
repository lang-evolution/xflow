const std = @import("std");
const ClauseHead = @import("./clause_head.zig");
const ClauseEndpoint = @import("./clause_endpoint.zig");

clause_head: ClauseHead,
endpoints: std.ArrayList(ClauseEndpoint),
