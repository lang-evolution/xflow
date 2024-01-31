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

const Other = struct {
    g: u8,
    f: u8,
};

const Container = struct {
    x: u8,
    y: []Other,
};

pub fn parser_container(alloc: std.mem.Allocator, src: []const u8) !mecha.Result(Container) {
    const parser = comptime mecha.combine(.{
        mecha.int(u8, .{ .max_digits = 1 }),
        mecha.combine(.{
            mecha.int(u8, .{ .max_digits = 1 }),
            mecha.int(u8, .{ .max_digits = 1 }),
        }).map(mecha.toStruct(Other)).many(.{}),
    }).map(mecha.toStruct(Container));
    return parser.parse(alloc, src);
}

pub fn parse_many(alloc: std.mem.Allocator, src: []const u8) !mecha.Result([][]const u8) {
    const parser = comptime mecha.string("ab").many(.{});
    return try parser.parse(alloc, src);
}

pub fn parse(alloc: std.mem.Allocator, src: []const u8) !mecha.Result([]Relation) {
    const parser = Relation.parse.many(.{ .separator = mecha.discard(mecha.ascii.whitespace.many(.{})) });
    return try parser.parse(alloc, src);
}

test {
    Endpoint.dontignore();
    
    // var arena = std.heap.ArenaAllocator.init(std.testing.allocator);
    // const alloc = arena.allocator();
    // defer arena.deinit();

    // const endpoints = std.ArrayList(ClauseEndpoint).init(alloc);
    // const clause_head_fields = std.ArrayList([]const u8).init(alloc);

    // const relation = Relation{
    //     .clause_head = ClauseHead{
    //         .name = "",
    //         .fields = clause_head_fields,
    //     },
    //     .endpoints = endpoints,
    // };

    // std.debug.print("got: {}\n", .{(try parser_container(alloc, "234")).value});

    // std.debug.print("got: {s}\n", .{(try parse(alloc, "CommentForm( asdf ,abc) :- a,b")).value[0].endpoints});

    // const result = (try parse_many(alloc, "abab")).value;
    // for (result) |item| {
    //     std.debug.print("got: {s}\n", .{item});
    // }

    // try testing.expectEqual(, undefined);
}
