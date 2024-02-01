const std = @import("std");
const testing = std.testing;
const mecha = @import("mecha");
const shared_combinators = @import("./shared_combinators.zig");

name: []const u8,
value: []const u8,

const Self = @This();

const ws = shared_combinators.ws;

pub const parser = mecha.combine(.{
    ws,
    shared_combinators.tag_or_attribute,
    ws,
    mecha.discard(mecha.ascii.char('=')),
    ws,
    mecha.oneOf(.{
        mecha.combine(.{
            mecha.discard(mecha.ascii.char('"')),
            mecha.ascii.not(mecha.ascii.char('"')).many(.{}),
            mecha.discard(mecha.ascii.char('"')),
        }),
        mecha.combine(.{
            mecha.discard(mecha.ascii.char('\'')),
            mecha.ascii.not(mecha.ascii.char('\'')).many(.{}),
            mecha.discard(mecha.ascii.char('\'')),
        }),
    }),
    ws,
}).map(mecha.toStruct(Self));

test {
    var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const expected_double_quotes = mecha.Result(Self){
        .value = Self{
            .name = "class",
            .value = "value ",
        },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, " class=\"value \""), expected_double_quotes);
    

    const expected_single_quotes = mecha.Result(Self){
        .value = Self{
            .name = "class",
            .value = "value ",
        },
        .rest = "",
    };

    try testing.expectEqualDeep(try parser.parse(alloc, " class='value '"), expected_single_quotes);
}
