const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");

const Param = struct { []const u8, []const u8 };

head_name: []const u8,
head_params: std.ArrayList(Param),

const Relation = @This();

const State = enum {
    not_started,
    head_name,
    opening_bracket,
    head_param_name,
    head_param_colon,
    head_param_type,
    head_param_comma,
    closing_bracket,
};

pub fn parse(alloc: std.mem.Allocator, input: []const u8) Parser.Result(Relation) {
    var offset: u64 = 0;
    var state = State.not_started;

    var head_name: []const u8 = "";
    const head_params = std.ArrayList(Param).init(alloc);

    var start_offset: u64 = 0;
    // var end_offset: u64 = 0;

    while (offset < input.len) {
        const c = input[offset];

        switch (state) {
            .not_started => {
                if (ascii.isAlphanumeric(c)) {
                    start_offset = offset;
                    state = State.head_name;
                }
            },
            .head_name => {
                if (!ascii.isAlphanumeric(c)) {
                    head_name = input[start_offset..offset];
                    state = State.opening_bracket;

                    return .{ .success = .{ .head_name = head_name, .head_params = head_params } };
                }
            },
            else => {},
        }

        offset += 1;
    }

    return .{ .failure = .{ 0, "not implemented" } };
}

test "Basic" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const head_params = std.ArrayList(Param).init(alloc);
    // try head_params.append(.{ "abc", "a123" });
    // try head_params.append(.{ "other", "g22" });

    const expected = Parser.Result(Relation){
        .success = .{
            .head_name = "Asdf",
            .head_params = head_params,
        },
    };

    const actual = parse(alloc, "Asdf(abc: a123, other :g22)");
    try testing.expectEqualDeep(expected, actual);
}
