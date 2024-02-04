const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const ascii = @import("./ascii.zig");

const HeadParam = struct { []const u8, []const u8 };
const ClauseParam = struct { bool, []const u8, []const u8 };
const Clause = struct { name: []const u8, params: std.ArrayList(ClauseParam) };

head_name: []const u8,
head_params: std.ArrayList(HeadParam),
clauses: std.ArrayList(Clause),

const Relation = @This();

const State = enum {
    not_started,
    head_name,
    head_opening_bracket,
    head_param_name,
    head_param_colon,
    head_param_type,
    head_closing_bracket,

    head_colon,
    head_minus,

    clause_name,
    clause_opening_bracket,
    clause_param_primary,
    clause_param_name,
    clause_param_colon,
    clause_param_type,
    clause_param_comma,
    clause_closing_bracket,
};

pub fn valid_relation_name(c: u8) bool {
    return ascii.isAlphanumeric(c) or c == '_';
}

pub fn valid_param_name(c: u8) bool {
    return ascii.isAlphanumeric(c) or c == '_';
}

pub fn parse(alloc: std.mem.Allocator, input: []const u8) Parser.Result(std.ArrayList(Relation)) {
    var offset: u64 = 0;
    var state = State.not_started;

    var relations = std.ArrayList(Relation).init(alloc);

    var head_name: []const u8 = "";
    var head_param_name: []const u8 = "";
    var head_params = std.ArrayList(HeadParam).init(alloc);

    var clause_name: []const u8 = "";
    var clause_param_primary = false;
    var clause_param_name: []const u8 = "";
    var clause_params = std.ArrayList(ClauseParam).init(alloc);

    var clauses = std.ArrayList(Clause).init(alloc);

    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    var block_finished = false;

    while (offset < input.len) {
        const c = input[offset];

        switch (state) {
            .not_started => {
                if (valid_relation_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.head_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected relation name" } };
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
                    state = State.head_opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Expected '('" } };
                }
            },
            .head_opening_bracket => {
                if (c == ')') {
                    state = State.head_closing_bracket;
                } else if (valid_relation_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.head_param_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected param name" } };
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
                    return .{ .failure = .{ offset, "Expected ':'" } };
                }
            },
            .head_param_colon => {
                if (valid_param_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.head_param_type;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected param type" } };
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
                    state = State.head_closing_bracket;
                } else if (c == ',') {
                    const head_param_type = input[start_offset .. end_offset + 1];
                    _ = head_params.append(.{ head_param_name, head_param_type }) catch null;
                    state = State.head_opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Expected ',' or ')'" } };
                }
            },
            .head_closing_bracket => {
                if (c == ':') {
                    state = State.head_colon;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected ':'" } };
                }
            },
            .head_colon => {
                if (c == '-') {
                    state = State.head_minus;
                } else {
                    return .{ .failure = .{ offset, "Expected '-'" } };
                }
            },
            .head_minus => {
                if (valid_relation_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.clause_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected '-'" } };
                }
            },

            .clause_name => {
                if (valid_relation_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected '('" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '(') {
                    clause_name = input[start_offset .. end_offset + 1];
                    state = State.clause_opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Expected '('" } };
                }
            },
            .clause_opening_bracket => {
                if (c == ')') {
                    state = State.clause_closing_bracket;
                    _ = clauses.append(.{ .name = clause_name, .params = clause_params }) catch null;
                } else if (c == '@') {
                    clause_param_primary = true;
                    state = State.clause_param_primary;
                } else if (valid_relation_name(c)) {
                    clause_param_primary = false;
                    start_offset = offset;
                    end_offset = offset;
                    state = State.clause_param_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected param name" } };
                }
            },
            .clause_param_primary => {
                if (valid_relation_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.clause_param_name;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected param name" } };
                }
            },
            .clause_param_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected ':'" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ':') {
                    clause_param_name = input[start_offset .. end_offset + 1];
                    state = State.clause_param_colon;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Expected ':'" } };
                }
            },
            .clause_param_colon => {
                if (valid_param_name(c)) {
                    start_offset = offset;
                    end_offset = offset;
                    state = State.clause_param_type;
                    block_finished = false;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected param type" } };
                }
            },
            .clause_param_type => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return .{ .failure = .{ offset, "Expected ',' or ')'" } };
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ')') {
                    const clause_param_type = input[start_offset .. end_offset + 1];
                    _ = clause_params.append(.{ clause_param_primary, clause_param_name, clause_param_type }) catch null;
                    _ = clauses.append(.{ .name = clause_name, .params = clause_params }) catch null;
                    state = State.clause_closing_bracket;
                } else if (c == ',') {
                    const clause_param_type = input[start_offset .. end_offset + 1];
                    _ = clause_params.append(.{ clause_param_primary, clause_param_name, clause_param_type }) catch null;
                    state = State.clause_opening_bracket;
                } else if (ascii.isWhitespace(c)) {
                    block_finished = true;
                } else {
                    return .{ .failure = .{ offset, "Expected ',' or ')'" } };
                }
            },
            .clause_closing_bracket => {
                if (c == ',') {
                    state = State.clause_name;
                } else if (c == '.') {
                    state = State.not_started;
                    _ = relations.append(.{ .head_name = head_name, .head_params = head_params, .clauses = clauses }) catch null;
                } else if (!ascii.isWhitespace(c)) {
                    return .{ .failure = .{ offset, "Expected '.' or a clause name" } };
                }
            },
            else => {},
        }

        offset += 1;
    }

    switch (state) {
        .not_started => {
            return .{ .success = relations };
        },
        .head_name => {
            return .{ .failure = .{ offset, "Expected '('" } };
        },
        .head_opening_bracket => {
            return .{ .failure = .{ offset, "Expected ')' or params" } };
        },
        .head_param_name => {
            return .{ .failure = .{ offset, "Expected ':'" } };
        },
        .head_param_colon => {
            return .{ .failure = .{ offset, "Expected param type" } };
        },
        .head_param_type => {
            return .{ .failure = .{ offset, "Expected ',' or ')'" } };
        },
        .head_closing_bracket => {
            return .{ .failure = .{ offset, "Expected '.'" } };
        },

        .clause_name => {
            return .{ .failure = .{ offset, "Expected '('" } };
        },
        .clause_opening_bracket => {
            return .{ .failure = .{ offset, "Expected ')' or params" } };
        },
        // TODO add descriptive errors
        else => {
            return .{ .failure = .{ offset, "Unknown Error" } };
        },
    }
}

// test "Wrong Relation Head Name" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const expected = Parser.Result(std.ArrayList(Relation)){
//         .failure = .{ 4, "Expected '('" },
//     };

//     const actual = parse(alloc, "Asdf$$ ().");
//     try testing.expectEqualDeep(expected, actual);
// }

// test "Wrong Characters After Space" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const expected = Parser.Result(std.ArrayList(Relation)){
//         .failure = .{ 5, "Expected '('" },
//     };

//     const actual = parse(alloc, "Asdf a ().");
//     try testing.expectEqualDeep(expected, actual);
// }

// test "Relation ends prematurely" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     const expected = Parser.Result(std.ArrayList(Relation)){
//         .failure = .{ 5, "Expected ')' or params" },
//     };

//     const actual = parse(alloc, "Asdf(");
//     try testing.expectEqualDeep(expected, actual);
// }

// test "Empty" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     var relations = std.ArrayList(Relation).init(alloc);

//     try relations.append(.{
//         .head_name = "Asdf",
//         .head_params = std.ArrayList(HeadParam).init(alloc),
//         .clauses = std.ArrayList(Clause).init(alloc),
//     });

//     const expected = Parser.Result(std.ArrayList(Relation)){ .success = relations };

//     const actual = parse(alloc, "Asdf  () . ");
//     Parser.print_result_error(std.ArrayList(Relation), actual);
//     try testing.expectEqualDeep(expected, actual);
// }

// test "Multiple Empty" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     var relations = std.ArrayList(Relation).init(alloc);

//     try relations.append(.{
//         .head_name = "Asdf",
//         .head_params = std.ArrayList(HeadParam).init(alloc),
//         .clauses = std.ArrayList(Clause).init(alloc),
//     });

//     try relations.append(.{
//         .head_name = "Other",
//         .head_params = std.ArrayList(HeadParam).init(alloc),
//         .clauses = std.ArrayList(Clause).init(alloc),
//     });

//     const expected = Parser.Result(std.ArrayList(Relation)){ .success = relations };

//     const actual = parse(alloc, "Asdf  ().\nOther().");
//     Parser.print_result_error(std.ArrayList(Relation), actual);
//     try testing.expectEqualDeep(expected, actual);
// }

// test "Params" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     var head_params = std.ArrayList(HeadParam).init(alloc);
//     try head_params.append(.{ "a", "a123" });
//     try head_params.append(.{ "other", "g22" });

//     var relations = std.ArrayList(Relation).init(alloc);

//     try relations.append(.{
//         .head_name = "A",
//         .head_params = head_params,
//         .clauses = std.ArrayList(Clause).init(alloc),
//     });

//     const expected = Parser.Result(std.ArrayList(Relation)){ .success = relations };

//     const actual = parse(alloc, "A  (a : a123, other :g22).");
//     Parser.print_result_error(std.ArrayList(Relation), actual);
//     try testing.expectEqualDeep(expected, actual);
// }

test "Clauses" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var relations = std.ArrayList(Relation).init(alloc);
    var clauses = std.ArrayList(Clause).init(alloc);
    var clause_params = std.ArrayList(ClauseParam).init(alloc);
    try clause_params.append(.{ true, "a", "b" });
    try clause_params.append(.{ false, "gg", "f11" });

    try clauses.append(.{ .name = "B", .params = clause_params });

    try relations.append(.{
        .head_name = "A",
        .head_params = std.ArrayList(HeadParam).init(alloc),
        .clauses = clauses,
    });

    const expected = Parser.Result(std.ArrayList(Relation)){ .success = relations };

    const actual = parse(alloc, "A() :- B(@a: b, gg: f11).");
    Parser.print_result_error(std.ArrayList(Relation), actual);
    try testing.expectEqualDeep(expected, actual);
}
