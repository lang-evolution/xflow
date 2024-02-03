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

pub fn valid_param_name(c: u8) bool {
    return ascii.isAlphanumeric(c) or c == '_';
}

pub fn parse(alloc: std.mem.Allocator, input: []const u8) Parser.Result(Relation) {
    var offset: u64 = 0;
    var state = State.not_started;

    var head_name: []const u8 = "";
    var head_param_name: []const u8 = "";
    var head_params = std.ArrayList(Param).init(alloc);

    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    var block_finished = false;

    while (offset < input.len) {
        const c = input[offset];

        switch (state) {
            .not_started => {
                if (valid_relation_name(c)) {
                    start_offset = offset;
                    state = State.head_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .head_name => {
                if (valid_relation_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected '('" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '(') {
                    head_name = input[start_offset .. end_offset + 1];
                    state = State.opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .opening_bracket => {
                if (c == ')') {
                    // TODO jump to clauses
                    return .{ .success = .{ .head_name = head_name, .head_params = head_params } };
                } else if (valid_relation_name(c)) {
                    start_offset = offset;
                    state = State.head_param_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .head_param_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected ':'" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ':') {
                    head_param_name = input[start_offset .. end_offset + 1];
                    state = State.head_param_colon;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .head_param_colon => {
                if (valid_param_name(c)) {
                    start_offset = offset;
                    state = State.head_param_type;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },
            .head_param_type => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected ',' or ')'" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ')') {
                    const head_param_type = input[start_offset .. end_offset + 1];
                    _ = head_params.append(.{ head_param_name, head_param_type }) catch null;
                    return .{ .success = .{ .head_name = head_name, .head_params = head_params } };
                } else if (c == ',') {
                    const head_param_type = input[start_offset .. end_offset + 1];
                    _ = head_params.append(.{ head_param_name, head_param_type }) catch null;
                    state = State.opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Invalid character" } };
                }
            },

            else => {},
        }

        offset += 1;
    }

    // TODO should return an arraylist of relations
    return .{ .failure = .{ offset, "Reached end of file while in the middle of parsing an object" } };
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

test "Empty" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const head_params = std.ArrayList(Param).init(alloc);

    const expected = Parser.Result(Relation){
        .success = .{
            .head_name = "Asdf",
            .head_params = head_params,
        },
    };

    const actual = parse(alloc, "Asdf  ()");
    Parser.print_result_error(Relation, actual);
    try testing.expectEqualDeep(expected, actual);
}

test "Params" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var head_params = std.ArrayList(Param).init(alloc);
    try head_params.append(.{ "abc", "a123" });
    try head_params.append(.{ "other", "g22" });

    const expected = Parser.Result(Relation){
        .success = .{
            .head_name = "Asdf",
            .head_params = head_params,
        },
    };

    const actual = parse(alloc, "Asdf  (abc : a123, other :g22)");
    Parser.print_result_error(Relation, actual);
    try testing.expectEqualDeep(expected, actual);
}
