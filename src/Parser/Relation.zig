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

pub fn valid_relation_name(c: u8) bool {
    return ascii.isAlphanumeric(c) or c == '_';
}

pub fn parse(alloc: std.mem.Allocator, input: []const u8) Parser.Result(Relation) {
    var offset: u64 = 0;
    var state = State.not_started;

    var head_name: []const u8 = "";
    const head_params = std.ArrayList(Param).init(alloc);

    // var head_param_name: []const u8 = "";

    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    var finished = false;

    while (offset < input.len) {
        const c = input[offset];

        switch (state) {
            .not_started => {
                if (valid_relation_name(c)) {
                    start_offset = offset;
                    state = State.head_name;
                    finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .head_name => {
                if (valid_relation_name(c)) {
                    if (finished) {
                        return .{ .failure = .{ offset, "Expected '('" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '(') {
                    head_name = input[start_offset .. end_offset + 1];
                    return .{ .success = .{ .head_name = head_name, .head_params = head_params } };
                } else if (ascii.isWhitespace(c)) {
                    finished = true;
                } else {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            // .head_name => {
            //     if (c == '(') {
            //         head_name = input[start_offset..end_offset];
            //         state = State.opening_bracket;
            //         start_offset = offset;
            //     } else if(!ascii.isWhitespace(c)) {
            //         end_offset = offset + 1;
            //     }
            // },
            // .opening_bracket => {
            //     if (!ascii.isWhitespace(c)) {
            //         start_offset = offset;
            //         state = State.head_param_name;
            //     }
            // },
            // .head_param_name => {
            //     if (c == ':') {
            //         std.debug.print("head_param_name '{s}'\n", .{head_param_name});
            //         return .{ .success = .{ .head_name = head_name, .head_params = head_params } };
            //     } else if (ascii.isWhitespace(c)) {
            //         head_param_name = input[start_offset..end_offset];
            //     } else {
            //         end_offset = offset + 1;
            //     }
            // },
            else => {},
        }

        offset += 1;
    }

    return .{ .failure = .{ 0, "not implemented" } };
}

test "Wrong Relation Head Name" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const expected = Parser.Result(Relation){
        .failure = .{ 4, "Invalid character" },
    };

    const actual = parse(alloc, "Asdf$$ ()");
    try testing.expectEqualDeep(expected, actual);
}

test "Wrong Characters After Space" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const expected = Parser.Result(Relation){
        .failure = .{ 5, "Expected '('" },
    };

    const actual = parse(alloc, "Asdf a ()");
    try testing.expectEqualDeep(expected, actual);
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

    const actual = parse(alloc, "Asdf  (abc, 1234 : a123, other :g22)");
    try testing.expectEqualDeep(expected, actual);
}
