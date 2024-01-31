const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const parser = @import("./parser.zig");
const EndpointField = @import("./endpoint_field.zig");

name: []const u8,
fields: []EndpointField,

pub fn dontignore() void {}

const ws = parser.ws;

const Self = @This();

pub const parse = mecha.combine(.{
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char('(')),
    ws,
    EndpointField.parse.many(.{ .separator = parser.comma_surrounded_by_spaces }),
    ws,
    mecha.discard(mecha.ascii.char(')')),
    ws,
}).map(mecha.toStruct(Self));

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    // const result = try parse.parse(alloc, "CommentId(@session: Session, id: Id)");
    const result = try parse.parse(alloc, "CommentId(@a: a, b: ggg)");
    std.debug.print("result: {any}", .{result.value.fields});
}
