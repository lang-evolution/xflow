const std = @import("std");
const testing = std.testing;

const OffsetRange = struct { u64, u64 };

// Ast Block
fn AB(comptime T: type) type {
    return struct { OffsetRange, T };
}

fn ab(start: u64, end: u64, x: anytype) AB(@TypeOf(x)) {
    return AB(@TypeOf(x)){ .{ start, end }, x };
}

// Because the above crashes when called with strings
fn ab_s(start: u64, end: u64, x: []const u8) AB([]const u8) {
    return AB([]const u8){ .{ start, end }, x };
}

const Result = union(enum) {
    success: std.ArrayList(AstItem),
    failure: struct {
        offset: u64,
        expected: []const u8,
        got: []const u8,
    },
};

pub fn print_result_error(result: Result) void {
    switch (result) {
        .failure => |err| std.debug.print("Offset: {}, Expected: {s}, Got: '{s}'\n", .{ err.offset, err.expected, err.got }),
        else => {},
    }
}

pub const HeadParam = AB(struct { AB([]const u8), AB([]const u8) });
pub const ClauseParam = AB(struct { AB(bool), AB([]const u8), AB([]const u8) });
pub const Clause = AB(struct { name: AB([]const u8), params: std.ArrayList(ClauseParam) });

pub const Relation = struct {
    head_name: AB([]const u8),
    head_params: std.ArrayList(HeadParam),
    clauses: std.ArrayList(Clause),
};

pub const Attribute = AB(struct { AB([]const u8), ?AB([]const u8) });

pub const Element = struct {
    name: AB([]const u8),
    attributes: std.ArrayList(Attribute),
    children: std.ArrayList(Element),
};

pub const AstItem = AB(union(enum) {
    relation: Relation,
    element: Element,
});

pub fn is_alphanumeric(c: u8) bool {
    return switch (c) {
        '0'...'9', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

pub fn is_whitespace(c: u8) bool {
    return for (whitespace) |other| {
        if (c == other)
            break true;
    } else false;
}

pub const whitespace = [_]u8{ ' ', '\t', '\n', '\r' };

pub fn valid_relation_name(c: u8) bool {
    return is_alphanumeric(c) or c == '_';
}

pub fn valid_param_name(c: u8) bool {
    return is_alphanumeric(c) or c == '_';
}

pub fn valid_element_name(c: u8) bool {
    return is_alphanumeric(c) or c == '_' or c == '-' or c == '.';
}

pub fn valid_attribute_name(c: u8) bool {
    return is_alphanumeric(c) or c == '_' or c == '-' or c == '.';
}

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
    clause_closing_bracket,

    el_opening_lt,
    el_opening_tag_name,
    el_opening_immediate_closing,
    el_attribute_name,
    el_attribute_equals,
    el_attribute_value,
    el_attribute_closing_quotes,
    el_children,
    el_closing_forward_slash,
    el_closing_tag_name,
};

fn state_failure_expected(state: State) []const u8 {
    return switch (state) {
        .not_started => "relation name or <",
        .head_name => "(",
        .head_opening_bracket => ") or params",
        .head_param_name => ":",
        .head_param_colon => "param type",
        .head_param_type => ", or )",
        .head_closing_bracket => ":-",
        .head_colon => "-",
        .head_minus => "clause name",
        .clause_name => "(",
        .clause_opening_bracket => ") or params",
        .clause_param_primary => "params",
        .clause_param_name => ":",
        .clause_param_colon => "param type",
        .clause_param_type => ", or .",
        .clause_closing_bracket => ". or ,",
        .el_opening_lt => "tag name",
        .el_opening_tag_name => "/",
        .el_opening_immediate_closing => ">",
        .el_attribute_name => "=",
        .el_attribute_equals => "\" or '",
        .el_attribute_value => "matching ' or \"",
        .el_attribute_closing_quotes => "attribute or /",
        .el_children => "<",
        .el_closing_forward_slash => "matching closing tag name",
        .el_closing_tag_name => ">",
    };
}

// const HTMLParser = struct {
//     current_parent: *Element,

//     attributes: std.ArrayList(Attribute),
//     children: std.ArrayList(Element),
//     opening_tag: AB([]const u8),
// };

pub fn parse(alloc: std.mem.Allocator, input: []const u8) Result {
    var offset: u64 = 0;
    var state = State.not_started;

    var ast_items = std.ArrayList(AstItem).init(alloc);

    var head_name: []const u8 = "";
    var head_param_name: []const u8 = "";
    var head_params = std.ArrayList(HeadParam).init(alloc);

    var clause_name: []const u8 = "";
    var clause_param_primary = false;
    var clause_param_name: []const u8 = "";
    var clause_params = std.ArrayList(ClauseParam).init(alloc);

    var clauses = std.ArrayList(Clause).init(alloc);

    // var el_tag_name: []const u8 = "";
    var el_attribute_name: []const u8 = "";
    var el_attribute_quote_char: u8 = ' ';
    var el_attributes = std.ArrayList(Attribute).init(alloc);

    // Html Parsing Stacks
    var stack_el_tag_name = std.ArrayList([]const u8).init(alloc);
    var stack_el_children = std.ArrayList(std.ArrayList(Element)).init(alloc);

    // var el_children = std.ArrayList(Element).init(alloc);

    var start_offset: u64 = 0;
    var end_offset: u64 = 0;

    var block_finished = false;

    var prev_state = State.not_started;
    var failure: Result = .{ .failure = .{ .offset = offset, .expected = state_failure_expected(state), .got = "End of File" } };

    // OffsetRanges for Ast Blocks
    var start_rel: u64 = 0;
    var start_head_name: u64 = 0;
    var end_head_name: u64 = 0;
    var start_head_param_name: u64 = 0;
    var end_head_param_name: u64 = 0;
    var start_clause: u64 = 0;
    var start_clause_name: u64 = 0;
    var end_clause_name: u64 = 0;
    var start_clause_param: u64 = 0;
    var start_clause_param_name: u64 = 0;
    var end_clause_param_name: u64 = 0;
    var start_clause_param_primary: u64 = 0;
    var end_clause_param_primary: u64 = 0;

    var start_el: u64 = 0;
    var start_el_tag: u64 = 0;
    var end_el_tag: u64 = 0;
    var start_el_attribute_name: u64 = 0;
    var end_el_attribute_name: u64 = 0;

    while (offset < input.len) {
        const c = input[offset];

        failure = .{ .failure = .{ .offset = offset, .expected = state_failure_expected(state), .got = &[1]u8{c} } };

        switch (state) {
            .not_started => {
                if (valid_relation_name(c)) {
                    state = State.head_name;
                    start_rel = offset;
                } else if (c == '<') {
                    state = State.el_opening_lt;
                    start_el = offset;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .head_name => {
                if (valid_relation_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '(') {
                    head_name = input[start_offset .. end_offset + 1];
                    start_head_name = start_offset;
                    end_head_name = end_offset + 1;
                    state = State.head_opening_bracket;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .head_opening_bracket => {
                if (c == ')') {
                    state = State.head_closing_bracket;
                } else if (valid_relation_name(c)) {
                    state = State.head_param_name;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .head_param_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ':') {
                    head_param_name = input[start_offset .. end_offset + 1];
                    start_head_param_name = start_offset;
                    end_head_param_name = end_offset + 1;
                    state = State.head_param_colon;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .head_param_colon => {
                if (valid_param_name(c)) {
                    state = State.head_param_type;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .head_param_type => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ')' or c == ',') {
                    const start_head_param_type = start_offset;
                    const end_head_param_type = end_offset + 1;

                    const head_param_type = input[start_offset .. end_offset + 1];
                    const head_param = ab(start_head_param_name, end_head_param_type, .{
                        ab(start_head_param_name, end_head_param_name, head_param_name),
                        ab(start_head_param_type, end_head_param_type, head_param_type),
                    });

                    _ = head_params.append(head_param) catch null;

                    if (c == ')') {
                        state = State.head_closing_bracket;
                    } else if (c == ',') {
                        state = State.head_opening_bracket;
                    }
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .head_closing_bracket => {
                if (c == ':') {
                    state = State.head_colon;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .head_colon => {
                if (c == '-') {
                    state = State.head_minus;
                } else {
                    return failure;
                }
            },
            .head_minus => {
                if (valid_relation_name(c)) {
                    state = State.clause_name;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },

            .clause_name => {
                if (valid_relation_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '(') {
                    clause_name = input[start_offset .. end_offset + 1];
                    state = State.clause_opening_bracket;
                    start_clause = start_offset;
                    start_clause_name = start_offset;
                    end_clause_name = end_offset + 1;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .clause_opening_bracket => {
                if (c == ')') {
                    state = State.clause_closing_bracket;
                    const end_clause = offset + 1;
                    _ = clauses.append(ab(start_clause, end_clause, .{
                        .name = .{ .{ start_clause_name, end_clause_name }, clause_name },
                        .params = clause_params,
                    })) catch null;
                } else if (c == '@') {
                    clause_param_primary = true;
                    state = State.clause_param_primary;
                    start_clause_param = offset;
                    start_clause_param_primary = offset;
                    end_clause_param_primary = offset + 1;
                } else if (valid_relation_name(c)) {
                    clause_param_primary = false;
                    state = State.clause_param_name;
                    start_clause_param = offset;
                    start_clause_param_primary = offset;
                    end_clause_param_primary = offset;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .clause_param_primary => {
                if (valid_relation_name(c)) {
                    state = State.clause_param_name;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .clause_param_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ':') {
                    clause_param_name = input[start_offset .. end_offset + 1];
                    start_clause_param_name = start_offset;
                    end_clause_param_name = end_offset + 1;
                    state = State.clause_param_colon;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .clause_param_colon => {
                if (valid_param_name(c)) {
                    state = State.clause_param_type;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .clause_param_type => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == ')' or c == ',') {
                    const clause_param_type = input[start_offset .. end_offset + 1];
                    const start_clause_param_type = start_offset;
                    const end_clause_param_type = end_offset + 1;

                    const end_clause_param = end_offset + 1;
                    _ = clause_params.append(ab(start_clause_param, end_clause_param, .{
                        ab(start_clause_param_primary, end_clause_param_primary, clause_param_primary),
                        ab(start_clause_param_name, end_clause_param_name, clause_param_name),
                        ab(start_clause_param_type, end_clause_param_type, clause_param_type),
                    })) catch null;
                    if (c == ')') {
                        _ = clauses.append(ab(start_clause_name, end_offset + 1, .{
                            .name = .{ .{ start_clause_name, end_clause_name }, clause_name },
                            .params = clause_params,
                        })) catch null;
                        state = State.clause_closing_bracket;
                    } else if (c == ',') {
                        state = State.clause_opening_bracket;
                    }
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .clause_closing_bracket => {
                if (c == ',') {
                    state = State.clause_name;
                } else if (c == '.') {
                    state = State.not_started;
                    _ = ast_items.append(ab(start_rel, offset + 1, .{
                        .relation = .{
                            .head_name = ab(start_head_name, end_head_name, head_name),
                            .head_params = head_params,
                            .clauses = clauses,
                        },
                    })) catch null;
                    clauses = std.ArrayList(Clause).init(alloc);
                    head_params = std.ArrayList(HeadParam).init(alloc);
                    clause_params = std.ArrayList(ClauseParam).init(alloc);
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_opening_lt => {
                if (valid_relation_name(c)) {
                    state = State.el_opening_tag_name;
                } else if (c == '/') {
                    state = State.el_closing_forward_slash;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_opening_tag_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        _ = stack_el_tag_name.append(input[start_offset .. end_offset + 1]) catch null;
                        _ = stack_el_children.append(std.ArrayList(Element).init(alloc)) catch null;

                        start_el_tag = start_offset;
                        end_el_tag = end_offset + 1;
                        std.debug.print("Opening: {s}\n", .{stack_el_tag_name.getLast()});

                        state = State.el_attribute_name;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '/') {
                    _ = stack_el_tag_name.append(input[start_offset .. end_offset + 1]) catch null;
                    _ = stack_el_children.append(std.ArrayList(Element).init(alloc)) catch null;
                    start_el_tag = start_offset;
                    end_el_tag = end_offset + 1;
                    state = State.el_opening_immediate_closing;
                } else if (c == '>') {
                    _ = stack_el_tag_name.append(input[start_offset .. end_offset + 1]) catch null;
                    _ = stack_el_children.append(std.ArrayList(Element).init(alloc)) catch null;
                    start_el_tag = start_offset;
                    end_el_tag = end_offset + 1;
                    std.debug.print("Opening: {s}\n", .{stack_el_tag_name.getLast()});

                    state = State.el_children;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .el_opening_immediate_closing => {
                if (c == '>') {
                    state = State.not_started;
                    _ = ast_items.append(ab(start_el, offset + 1, .{ .element = .{
                        .name = ab(start_el_tag, end_el_tag, stack_el_tag_name.pop()),
                        .attributes = el_attributes,
                        .children = std.ArrayList(Element).init(alloc),
                    } })) catch null;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_attribute_name => {
                if (valid_attribute_name(c)) {
                    if (block_finished) {
                        el_attribute_name = input[start_offset .. end_offset + 1];
                        start_el_attribute_name = start_offset;
                        end_el_attribute_name = end_offset + 1;

                        _ = el_attributes.append(ab(start_el_attribute_name, end_el_attribute_name, .{
                            ab_s(start_el_attribute_name, end_el_attribute_name, el_attribute_name),
                            undefined,
                        })) catch null;

                        start_offset = offset;
                        end_offset = offset;
                        block_finished = false;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '=' or c == '/' or c == '>') {
                    el_attribute_name = input[start_offset .. end_offset + 1];
                    start_el_attribute_name = start_offset;
                    end_el_attribute_name = end_offset + 1;

                    if (c == '=') {
                        state = State.el_attribute_equals;
                    } else if (c == '/' or c == '>') {
                        _ = el_attributes.append(ab(start_el_attribute_name, end_el_attribute_name, .{
                            ab_s(start_el_attribute_name, end_el_attribute_name, el_attribute_name),
                            undefined,
                        })) catch null;

                        if (c == '/') {
                            state = State.el_opening_immediate_closing;
                        } else if (c == '>') {
                            // TODO
                        }
                    }
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
            .el_attribute_equals => {
                if (c == '\'' or c == '"') {
                    el_attribute_quote_char = c;
                    state = State.el_attribute_value;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_attribute_value => {
                if (c == el_attribute_quote_char) {
                    const el_attribute_value = input[start_offset + 1 .. offset];
                    const start_el_attribute_value = start_offset + 1;
                    const end_el_attribute_value = offset;

                    _ = el_attributes.append(ab(start_el_attribute_name, end_el_attribute_value, .{
                        ab_s(start_el_attribute_name, end_el_attribute_name, el_attribute_name),
                        ab_s(start_el_attribute_value, end_el_attribute_value, el_attribute_value),
                    })) catch null;

                    state = State.el_attribute_closing_quotes;
                }
            },
            .el_attribute_closing_quotes => {
                if (valid_attribute_name(c)) {
                    state = State.el_attribute_name;
                } else if (c == '/') {
                    state = State.el_opening_immediate_closing;
                } else if (c == '>') {
                    state = State.el_children;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_children => {
                if (c == '<') {
                    state = State.el_opening_lt;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_closing_forward_slash => {
                if (valid_attribute_name(c)) {
                    state = State.el_closing_tag_name;
                } else if (!is_whitespace(c)) {
                    return failure;
                }
            },
            .el_closing_tag_name => {
                if (valid_param_name(c)) {
                    if (block_finished) {
                        return failure;
                    } else {
                        end_offset = offset;
                    }
                } else if (c == '>') {
                    std.debug.print("Closing: {s}\n", .{input[start_offset .. end_offset + 1]});

                    // el_attribute_name = input[start_offset .. end_offset + 1];
                    // start_el_attribute_name = start_offset;
                    // end_el_attribute_name = end_offset + 1;

                    state = State.not_started;
                } else if (is_whitespace(c)) {
                    block_finished = true;
                } else {
                    return failure;
                }
            },
        }

        if (prev_state != state) {
            start_offset = offset;
            end_offset = offset;
            block_finished = false;
        }
        prev_state = state;

        offset += 1;
    }

    if (state == State.not_started) {
        return .{ .success = ast_items };
    } else {
        failure.failure.got = "End of File";
        return failure;
    }
}

test "Relations" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var ast_items = std.ArrayList(AstItem).init(alloc);

    var head_params0 = std.ArrayList(HeadParam).init(alloc);
    try head_params0.append(ab(2, 9, .{ ab_s(2, 3, "a"), ab_s(5, 9, "a123") }));
    try head_params0.append(ab(11, 21, .{ ab_s(11, 16, "other"), ab_s(18, 21, "g22") }));

    var clauses0 = std.ArrayList(Clause).init(alloc);
    var clause_params0 = std.ArrayList(ClauseParam).init(alloc);
    try clause_params0.append(ab(28, 33, .{ ab(28, 29, true), ab_s(29, 30, "a"), ab_s(32, 33, "b") }));
    try clause_params0.append(ab(35, 42, .{ ab(35, 35, false), ab_s(35, 37, "gg"), ab_s(39, 42, "f11") }));

    try clauses0.append(ab(26, 42, .{ .name = ab_s(26, 27, "B"), .params = clause_params0 }));

    var clauses1 = std.ArrayList(Clause).init(alloc);
    try clauses1.append(ab(52, 55, .{ .name = ab_s(52, 53, "C"), .params = std.ArrayList(ClauseParam).init(alloc) }));

    try ast_items.append(ab(0, 44, .{ .relation = .{
        .head_name = ab_s(0, 1, "A"),
        .head_params = head_params0,
        .clauses = clauses0,
    } }));

    try ast_items.append(ab(45, 56, .{ .relation = .{
        .head_name = ab_s(45, 46, "G"),
        .head_params = std.ArrayList(HeadParam).init(alloc),
        .clauses = clauses1,
    } }));

    const expected = Result{ .success = ast_items };

    const actual = parse(alloc, @embedFile("parser_examples/relations.xfl"));
    print_result_error(actual);
    try testing.expectEqualDeep(expected, actual);
}

// test "HTML Attributes" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     var attributes = std.ArrayList(Attribute).init(alloc);
//     try attributes.append(ab(5, 19, .{ ab_s(5, 10, "class"), ab_s(12, 19, " class0") }));
//     try attributes.append(ab(21, 31, .{ ab_s(21, 31, "standalone"), null }));
//     try attributes.append(ab(33, 34, .{ ab_s(33, 34, "a"), null }));
//     try attributes.append(ab(35, 36, .{ ab_s(35, 36, "b"), null }));

//     var ast_items = std.ArrayList(AstItem).init(alloc);
//     const element = .{
//         .name = ab_s(1, 4, "div"),
//         .attributes = attributes,
//         .children = std.ArrayList(Element).init(alloc),
//     };

//     try ast_items.append(ab(0, 38, .{ .element = element }));
//     const expected = Result{ .success = ast_items };

//     const actual = parse(alloc, @embedFile("parser_examples/html_attributes.html"));
//     print_result_error(actual);
//     try testing.expectEqualDeep(expected, actual);
// }

test "HTML Children" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var children = std.ArrayList(Element).init(alloc);

    const child0 = .{
        .name = ab_s(1, 4, "span"),
        .attributes = std.ArrayList(Attribute).init(alloc),
        .children = std.ArrayList(Element).init(alloc),
    };
    try children.append(child0);

    const element = .{
        .name = ab_s(1, 4, "div"),
        .attributes = std.ArrayList(Attribute).init(alloc),
        .children = children,
    };

    var ast_items = std.ArrayList(AstItem).init(alloc);
    try ast_items.append(ab(0, 37, .{ .element = element }));
    // const expected = Result{ .success = ast_items };

    const actual = parse(alloc, @embedFile("parser_examples/html_children.html"));
    print_result_error(actual);
    // try testing.expectEqualDeep(expected, actual);
}
