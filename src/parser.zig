const std = @import("std");
const testing = std.testing;
const Relation = @import("./relation.zig");
const Endpoint = @import("./endpoint.zig");
const mecha = @import("mecha");

pub const valid_name = mecha.oneOf(.{
    mecha.ascii.alphanumeric,
    mecha.ascii.char('_'),
});

pub const ws = mecha.discard(mecha.opt(mecha.ascii.whitespace));

pub const comma_surrounded_by_spaces = mecha.combine(.{
    ws,
    mecha.discard(mecha.ascii.char(',')),
    ws,
});

pub const parse = Relation.parse.many(.{ .separator = mecha.discard(mecha.ascii.whitespace.many(.{})) });

test {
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

    const result = try parse.parse(alloc, "AB(ab) :- A(). \n CD(cd) :- D().");
    try testing.expectEqualDeep(result.value[0], relation0);
    try testing.expectEqualDeep(result.value[1], relation1);
}
