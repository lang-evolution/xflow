const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");
const EndpointField = @import("./endpoint_field.zig");

name: []const u8,
fields: []const EndpointField,

const ws = shared_combinators.ws;

const Self = @This();

pub const parser = mecha.combine(.{
    ws,
    mecha.ascii.alphanumeric.many(.{}),
    ws,
    mecha.discard(mecha.ascii.char('(')),
    ws,
    EndpointField.parser.many(.{ .separator = shared_combinators.comma_surrounded_by_spaces }),
    ws,
    mecha.discard(mecha.ascii.char(')')),
    ws,
}).map(mecha.toStruct(Self));

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const fields = .{
        EndpointField{ .primary_key = true, .name = "session", .ty = "Session" },
        EndpointField{ .primary_key = false, .name = "id", .ty = "Id" },
    };

    const expected = mecha.Result(Self){
        .value = Self{ .name = "CommentId", .fields = &fields },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, "CommentId(@session: Session, id: Id)"), expected);
}
