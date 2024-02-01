const std = @import("std");
const testing = std.testing;
const Relation = @import("./relation.zig");
const Endpoint = @import("./endpoint.zig");
const mecha = @import("mecha");
const html = @import("./html.zig");

pub const parser = Relation.parser.many(.{ .separator = mecha.discard(mecha.ascii.whitespace.many(.{})) });

test {
    html.dontignore();
}

test "Multiple Relations" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const endpoint0 = Endpoint{
        .name = "A",
        .fields = &.{},
    };

    const relation0 = Relation{
        .head_name = "AB",
        .head_fields = &.{"ab"},
        .endpoints = &.{endpoint0},
    };

    const endpoint1 = Endpoint{
        .name = "D",
        .fields = &.{},
    };

    const relation1 = Relation{
        .head_name = "CD",
        .head_fields = &.{"cd"},
        .endpoints = &.{endpoint1},
    };

    const result = try parser.parse(alloc, @embedFile("parser_examples/relations.xfl"));
    try testing.expectEqualDeep(result.value[0], relation0);
    try testing.expectEqualDeep(result.value[1], relation1);
}
