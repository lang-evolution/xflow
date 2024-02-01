const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");
const HtmlAttribute = @import("./html_attribute.zig");

pub fn dontignore() void {}

const Self = @This();

name: []const u8,
attributes: []const HtmlAttribute,
children: []const Self,

const ws = shared_combinators.ws;

fn toEmptyChildren(_: void) []const Self {
    return &.{};
}

pub const parser = mecha.combine(.{
    ws,
    mecha.discard(mecha.ascii.char('<')),
    ws,
    shared_combinators.tag_or_attribute,
    ws,
    HtmlAttribute.parser.many(.{ .separator = ws }),
    ws,
    mecha.discard(mecha.ascii.char('/')),
    ws,
    mecha.discard(mecha.ascii.char('>')),
    ws,
    mecha.noop.map(toEmptyChildren),
}).map(mecha.toStruct(Self));

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const expected_simplest = mecha.Result(Self){
        .value = Self{
            .name = "div",
            .attributes = &.{},
            .children = &.{},
        },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, @embedFile("parser_examples/html_simplest.html")), expected_simplest);

    const expected_attributes = mecha.Result(Self){
        .value = Self{
            .name = "div",
            .attributes = &.{
                HtmlAttribute{ .name = "class", .value = " class0" },
            },
            .children = &.{},
        },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, @embedFile("parser_examples/html_attributes.html")), expected_attributes);
}
