const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const parser = @import("./parser.zig");
const EndpointField = @import("./endpoint_field.zig");

name: []const u8,
fields: []const EndpointField,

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

    const fields = [_]EndpointField{
        EndpointField{ .primary_key = true, .name = "session", .ty = "Session" },
        EndpointField{ .primary_key = false, .name = "id", .ty = "Id" },
    };

    const expected = mecha.Result(Self){
        .value = Self{ .name = "CommentId", .fields = &fields },
        .rest = &[_]u8{},
    };
    
    try testing.expectEqualDeep(try parse.parse(alloc, "CommentId(@session: Session, id: Id)"), expected);
}
