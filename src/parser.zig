const std = @import("std");
const testing = std.testing;
const Relation = @import("./relation.zig");
const ClauseHead = @import("./clause_head.zig");
const ClauseEndpoint = @import("./clause_endpoint.zig");
const mecha = @import("mecha");

pub fn parse(src: []const u8) void {
    std.debug.print("todo parse: {}", src); 
}

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const endpoints = std.ArrayList(ClauseEndpoint).init(alloc);
    // const clause_head_fields = std.ArrayList([]const u8).init(alloc);

    // const relation = Relation{
    //     .clause_head = ClauseHead{
    //         .name = "",
    //         .fields = clause_head_fields,
    //     },
    //     .endpoints = endpoints,
    // };

    const parser = mecha.int(u8, .{});
    const result = try parser.parse(alloc, "2");

    std.debug.print("asdf {}", .{result});

    // try testing.expectEqual(, undefined);
}
