const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");
const HtmlAttribute = @import("./html_attribute.zig");

pub fn dontignore() void {}

const Self = @This();

name: []const u8,
attributes: []const HtmlAttribute,
children: []Self,

const ws = shared_combinators.ws;

fn toEmptyChildren(_: void) []Self {
    return &.{};
}

pub const closed_immediately = mecha.combine(.{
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
    ws,
});

pub const closed_later = mecha.combine(.{
    ws,
    mecha.discard(mecha.ascii.char('<')),
    ws,
    shared_combinators.tag_or_attribute,
    ws,
    HtmlAttribute.parser.many(.{ .separator = ws }),
    ws,
    mecha.discard(mecha.ascii.char('>')),
    ws,
    mecha.ref(htmlRef).many(.{ .separator = ws }),
    ws,
    mecha.discard(mecha.ascii.char('<')),
    ws,
    mecha.discard(mecha.ascii.char('/')),
    ws,
    mecha.discard(shared_combinators.tag_or_attribute),
    ws,
    mecha.discard(mecha.ascii.char('>')),
    ws,
});

fn htmlRef() mecha.Parser(Self) {
    return parser;
}

pub const parser = mecha.oneOf(.{
    closed_immediately,
    closed_later,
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

    const children_const: []const Self = &.{
        Self{
            .name = "span",
            .attributes = &.{},
            .children = &.{},
        },
    };

    const expected_children = mecha.Result(Self){
        .value = Self{
            .name = "div",
            .attributes = &.{},
            .children = @constCast(children_const),
        },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, @embedFile("parser_examples/html_children.html")), expected_children);
}
