const std = @import("std");
const testing = std.testing;
const Relation = @import("./relation.zig");
const ClauseHead = @import("./clause_head.zig");
const ClauseEndpoint = @import("./clause_endpoint.zig");
const mecha = @import("mecha");

const Container = struct {
    x: u8,
    y: u8,
};

pub fn parser_container(alloc: std.mem.Allocator, src: []const u8) !mecha.Result(Container) {
    const parser = comptime mecha.combine(.{
        mecha.int(u8, .{ .max_digits = 1 }),
        mecha.int(u8, .{ .max_digits = 1 }),
    }).map(mecha.toStruct(Container));
    return parser.parse(alloc, src);
}

pub fn parse_many(alloc: std.mem.Allocator, src: []const u8) !mecha.Result([][]const u8) {
    const parser = comptime mecha.string("ab").many(.{ .collect = true });
    return try parser.parse(alloc, src);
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

    // std.debug.print("asdf {}", .{try parser_container(alloc, "23")});

    const result = (try parse_many(alloc, "abab")).value;
    for (result) |item| {
        std.debug.print("got: {s}", .{item});
    }

    // try testing.expectEqual(, undefined);
}
