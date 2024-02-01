const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");

pub fn dontignore() void {}

const Self = @This();

name: []const u8,
// attributes: []const [2]([]const u8),
// children: []const Self,

const ws = shared_combinators.ws;

pub const tag_name = mecha.oneOf(.{
    mecha.ascii.alphanumeric,
    mecha.ascii.char('_'),
    mecha.ascii.char('-'),
}).many(.{});

pub const parser = mecha.combine(.{
    ws,
    mecha.discard(mecha.ascii.char('<')),
    ws,
    tag_name,
    ws,
    mecha.discard(mecha.ascii.char('/')),
    ws,
    mecha.discard(mecha.ascii.char('>')),
    ws,
});

test "Simplest" {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const expected = mecha.Result([]u8){
    //     // .value = Self{
    //     //     .name = "div",
    //     //     .attributes = &.{},
    //     //     .children = &.{},
    //     // },
    //     .value = "div",
    //     .rest = "",
    // };

    const expected = "div";

    try testing.expectEqualDeep((try parser.parse(alloc, @embedFile("parser_examples/html_simplest.html"))).value, expected);
}
