const std = @import("std");
const EndpointField = @import("./endpoint_field.zig");

not: bool,
name: []const u8,
fields: std.ArrayList(EndpointField),
