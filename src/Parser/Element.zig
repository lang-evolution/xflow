const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");
const Attribute = @import("./Attribute.zig");

const Element = @This();

name: []const u8,
attributes: std.ArrayList(Attribute),
children: std.ArrayList(Element),

const State = enum {
    not_started,

    opening_less_than,
    opening_tag_name,
    immediate_closing,

    attributes,

    opening_greater_than,

    children,

    closing_less_than,
    closing_forward_slash,
    closing_tag_name,
    closing_greater_than,
};

pub fn deinit_result(self: Parser.Result(Element)) void {
    switch (self) {
        .success => |element| element.deinit(),
        else => {},
    }
}

pub fn deinit(self: Element) void {
    self.attributes.deinit();
    for (self.children.items) |child| {
        child.deinit();
    }
    self.children.deinit();
}

pub fn parse(parser: *Parser) Parser.Result(Element) {
    var offset = parser.offset;
    var state = State.not_started;

    var name: []const u8 = "";
    var attributes = std.ArrayList(Attribute).init(parser.alloc);
    var children = std.ArrayList(Element).init(parser.alloc);

    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    while (offset < parser.input.len) {
        const c = parser.input[offset];

        switch (state) {
            .not_started => {
                if (c == '<') {
                    state = State.opening_less_than;
                }
            },
            .opening_less_than => {
                if (!ascii.isWhitespace(c)) {
                    start_offset = offset;
                    state = State.opening_tag_name;
                }
            },
            .opening_tag_name => {
                const name_so_far = parser.input[start_offset..offset];
                if (ascii.isWhitespace(c)) {
                    state = State.attributes;
                    name = name_so_far;
                } else if (c == '>') {
                    state = State.children;
                    name = name_so_far;
                } else if (c == '/') {
                    state = State.immediate_closing;
                    name = name_so_far;
                }
            },
            .attributes => {
                parser.offset = offset;
                switch (Attribute.parse(parser)) {
                    .success => |attribute| {
                        offset = parser.offset;
                        _ = attributes.append(attribute) catch null;
                    },
                    else => {},
                }

                if (c == '>') {
                    state = State.children;
                } else if (c == '/') {
                    state = State.immediate_closing;
                }
            },
            .immediate_closing => {
                if (c == '>') {
                    return .{ .success = .{
                        .name = name,
                        .attributes = attributes,
                        .children = children,
                    } };
                }
            },
            .children => {
                parser.offset = offset;
                switch (Element.parse(parser)) {
                    .success => |child| {
                        offset = parser.offset;
                        _ = children.append(child) catch null;
                    },
                    else => {},
                }

                if (parser.input[offset] == '<') {
                    state = State.closing_less_than;
                }
            },
            .closing_less_than => {
                if (c == '/') {
                    state = State.closing_forward_slash;
                }
            },
            .closing_forward_slash => {
                if (!ascii.isWhitespace(c)) {
                    start_offset = offset;
                    state = State.closing_tag_name;
                }
            },
            .closing_tag_name => {
                if (c == '>') {
                    if (end_offset == 0) {
                        return .{ .failure = .{ offset, "Expected tag name before '>' character" } };
                    } else {
                        const closing_name = parser.input[start_offset .. end_offset + 1];
                        if (!std.mem.eql(u8, closing_name, name)) {
                            return .{ .failure = .{ offset, "Opening and closing tags don't match" } };
                        } else {
                            return .{ .success = .{
                                .name = name,
                                .attributes = attributes,
                                .children = children,
                            } };
                        }
                    }
                    state = State.closing_greater_than;
                } else if (!ascii.isWhitespace(c)) {
                    end_offset = offset;
                }
            },
            else => {},
        }
        offset += 1;
    }

    const error_message: []const u8 = switch (state) {
        .not_started => "Expected non-whitespace character",

        .opening_less_than => "Expected opening '<' sign",
        .opening_tag_name => "Expected valid tag name",
        .immediate_closing => "Expected closing '>'",

        .attributes => "Expected closing '>'",

        .opening_greater_than => "Expected closing '>'",

        .children => "Expected '<' sign",

        .closing_less_than => "Expected '<' sign",
        .closing_forward_slash => "Expected '/' sign",
        .closing_tag_name => "Expected tag name",
        .closing_greater_than => "Expected '>' sign",
    };

    return .{ .failure = .{ offset, error_message } };
}

test "Immediate Closing" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var parser = Parser.init(alloc, "<div />");

    const expected = Parser.Result(Element){
        .success = .{
            .name = "div",
            .attributes = std.ArrayList(Attribute).init(parser.alloc),
            .children = std.ArrayList(Element).init(parser.alloc),
        },
    };
    defer Element.deinit_result(expected);

    try testing.expectEqualDeep(expected, parse(&parser));
}

test "Simplest" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var parser = Parser.init(alloc, "<div>< / div >");

    const expected = Parser.Result(Element){
        .success = .{
            .name = "div",
            .attributes = std.ArrayList(Attribute).init(parser.alloc),
            .children = std.ArrayList(Element).init(parser.alloc),
        },
    };
    defer Element.deinit_result(expected);

    try testing.expectEqualDeep(expected, parse(&parser));
}

test "Attributes" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var parser = Parser.init(alloc, "<div class='asdf' other='g' >< / div >");

    var attributes = std.ArrayList(Attribute).init(parser.alloc);
    try attributes.append(.{ .name = "class", .value = "asdf" });
    try attributes.append(.{ .name = "other", .value = "g" });

    const children = std.ArrayList(Element).init(parser.alloc);

    const expected = Parser.Result(Element){
        .success = .{
            .name = "div",
            .attributes = attributes,
            .children = children,
        },
    };

    const actual = parse(&parser);

    try testing.expectEqualDeep(expected, actual);
}

test "Children" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var parser = Parser.init(alloc, "<div><span></span></div>");

    var children = std.ArrayList(Element).init(parser.alloc);
    try children.append(.{
        .name = "span",
        .attributes = std.ArrayList(Attribute).init(parser.alloc),
        .children = std.ArrayList(Element).init(parser.alloc),
    });

    const expected = Parser.Result(Element){
        .success = .{
            .name = "div",
            .attributes = std.ArrayList(Attribute).init(parser.alloc),
            .children = children,
        },
    };
    defer Element.deinit_result(expected);

    const actual = parse(&parser);
    try testing.expectEqualDeep(expected, actual);
}
