const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");
const pretty = @import("pretty");
const Reporter = @import("./Reporter.zig");
const Pointer = std.builtin.Type.Pointer;

allocator: std.mem.Allocator,
tokens: []const Token,
token_offset: usize = 0,
depth: usize = 0,
reporter: ?*Reporter,
last_between_scan: usize = 0,
const_scan_positions: std.StringHashMap(ScanPosition),

const Parser = @This();

pub const ScanPosition = struct {
    offset: usize,
    depth: usize,
};

pub const Failure = struct {
    expected: V,
    found: ?Token,
};

pub const FailureOptions = struct {
    expected: std.ArrayList(V),
    found: ?Token,
};

pub fn InnerParseResult(comptime T: type) type {
    return union(enum) {
        success: struct { result: T, prev_failures: std.ArrayList(Failure) },
        failures: std.ArrayList(Failure),
    };
}

pub fn Terminal(comptime variant: V) type {
    return struct {
        variant: V = variant,
        term_value: ?[]const u8 = null,
        location: Location = Location.zero,

        pub const terminal_variant = variant;
    };
}

pub fn getTerminalVariant(comptime T: type) ?V {
    switch (@typeInfo(T)) {
        .Struct => {
            if (@hasDecl(T, "terminal_variant")) {
                return T.terminal_variant;
            }
        },
        else => {},
    }

    return null;
}

pub fn Optional(T: anytype) type {
    return union(enum) {
        some: T,
        none: struct {},
    };
}

fn optionalType(T: type) type {
    return @typeInfo(T).Union.fields[0].type;
}

pub fn optToOpt(opt: anytype) ?optionalType(@TypeOf(opt)) {
    switch (opt) {
        .some => |some| {
            return some;
        },
        .none => {
            return null;
        },
    }
}

pub fn Separated(comptime outer_sep: V, comptime T: type) type {
    return struct {
        sep_items: []T,

        pub const separated_separator = outer_sep;
    };
}

pub fn getSeparator(comptime T: type) ?V {
    switch (@typeInfo(T)) {
        .Struct => {
            if (@hasDecl(T, "separated_separator")) {
                return T.separated_separator;
            }
        },
        else => {},
    }

    return null;
}

pub fn Between(comptime operators: []const V, comptime T: type) type {
    return struct {
        pub const BetweenItem = union(enum) {
            value: T,
            operator: V,
        };

        between_items: []BetweenItem,

        pub const Item = T;
        pub const between_operators = operators;
    };
}

pub fn getBetweenOperators(comptime T: type) ?[]const V {
    switch (@typeInfo(T)) {
        .Struct => {
            if (@hasDecl(T, "between_operators")) {
                return T.between_operators;
            }
        },
        else => {},
    }

    return null;
}

fn getFailureOptions(allocator: std.mem.Allocator, failures: std.ArrayList(Failure)) !FailureOptions {
    var max_offset: usize = 0;

    for (failures.items) |failure| {
        if (failure.found) |found| {
            const offset = found.location.offset_start;
            if (offset > max_offset) {
                max_offset = offset;
            }
        }
    }

    var new_variants = std.ArrayList(V).init(allocator);
    var token: ?Token = null;

    for (failures.items) |failure| {
        if (failure.found) |found| {
            const offset = found.location.offset_start;

            if (offset == max_offset) {
                var exists = false;
                for (new_variants.items) |new_variant| {
                    if (failure.expected == new_variant) {
                        exists = true;
                    }
                }

                if (!exists) {
                    try new_variants.append(failure.expected);
                    token = failure.found;
                }
            }
        }
    }

    return .{ .expected = new_variants, .found = token };
}

const ParserErrors = error{
    OutOfMemory,
    ParserOpenCloseMismatch,
    B_match_open_missing,
};

fn parseInner(self: *Parser, comptime T: type, depth: usize) ParserErrors!InnerParseResult(T) {
    if (comptime getBetweenOperators(T)) |between_operators| {
        var results = std.ArrayList(T.BetweenItem).init(self.allocator);

        var prev_failures = std.ArrayList(Failure).init(self.allocator);
        var got_at_least_one = false;

        if (self.last_between_scan == self.token_offset) {
            return .{ .failures = prev_failures };
        }
        // self.last_between_scan = self.token_offset;

        outer: while (true) {
            var prev_offset = self.token_offset;

            switch (try self.parseInner(T.Item, depth + 1)) {
                .success => |success| {
                    const result = success.result;
                    try prev_failures.appendSlice(success.prev_failures.items);
                    try results.append(.{ .value = result });
                    got_at_least_one = true;
                },
                .failures => |failures| {
                    try prev_failures.appendSlice(failures.items);
                    self.token_offset = prev_offset;
                    break;
                },
            }

            prev_offset = self.token_offset;

            inline for (between_operators) |between_operator| {
                switch (try self.parseInner(Terminal(between_operator), depth + 1)) {
                    .success => |success| {
                        try prev_failures.appendSlice(success.prev_failures.items);
                        try results.append(.{ .operator = between_operator });
                        continue :outer;
                    },
                    .failures => |failures| {
                        try prev_failures.appendSlice(failures.items);
                        self.token_offset = prev_offset;
                    },
                }
            }
        }

        if (got_at_least_one) {
            return .{
                .success = .{
                    .result = .{ .between_items = results.items },
                    .prev_failures = prev_failures,
                },
            };
        } else {
            return .{ .failures = prev_failures };
        }
    } else if (comptime getSeparator(T)) |separator| {
        const arr_type = @typeInfo(T).Struct.fields[0].type;
        const item_type = @typeInfo(arr_type).Pointer.child;

        var results = std.ArrayList(item_type).init(self.allocator);

        var prev_failures = std.ArrayList(Failure).init(self.allocator);
        var got_at_least_one = false;

        while (true) {
            const prev_offset = self.token_offset;
            switch (try self.parseInner(item_type, depth + 1)) {
                .success => |success| {
                    const result = success.result;
                    try prev_failures.appendSlice(success.prev_failures.items);
                    try results.append(result);
                    got_at_least_one = true;
                },
                .failures => |failures| {
                    try prev_failures.appendSlice(failures.items);
                    self.token_offset = prev_offset;
                    break;
                },
            }
            switch (try self.parseInner(Terminal(separator), depth + 1)) {
                .success => |success| {
                    try prev_failures.appendSlice(success.prev_failures.items);
                },
                .failures => |failures| {
                    try prev_failures.appendSlice(failures.items);
                    break;
                },
            }
        }

        if (got_at_least_one) {
            return .{
                .success = .{
                    .result = .{ .sep_items = results.items },
                    .prev_failures = prev_failures,
                },
            };
        } else {
            return .{ .failures = prev_failures };
        }
    } else if (comptime getTerminalVariant(T)) |default_value| {
        if (self.tokens.len > self.token_offset) {
            const token = self.tokens[self.token_offset];
            if (default_value == token.variant) {
                self.token_offset += 1;
                return .{
                    .success = .{
                        .result = .{
                            .term_value = token.lexeme,
                            .location = token.location,
                        },
                        .prev_failures = std.ArrayList(Failure).init(self.allocator),
                    },
                };
            } else {
                var failures = std.ArrayList(Failure).init(self.allocator);
                try failures.append(.{
                    .expected = default_value,
                    .found = token,
                });
                return .{ .failures = failures };
            }
        } else {
            var failures = std.ArrayList(Failure).init(self.allocator);
            try failures.append(.{
                .expected = default_value,
                .found = null,
            });
            return .{ .failures = failures };
        }
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: T = undefined;
                var prev_failures = std.ArrayList(Failure).init(self.allocator);

                var matching_field: ?[]const u8 = null;
                var matching_field_location: ?Location = null;

                inline for (str.fields) |field| {
                    switch (try self.parseInner(field.type, depth + 1)) {
                        .success => |success| {
                            const field_value = success.result;
                            try prev_failures.appendSlice(success.prev_failures.items);
                            @field(result, field.name) = field_value;
                            if (comptime std.mem.eql(u8, field.name, "B_match_open")) {
                                matching_field = field_value.term_value.?;
                                matching_field_location = field_value.location;
                            }
                            if (comptime std.mem.eql(u8, field.name, "B_match_close")) {
                                if (matching_field) |matching_field_inner| {
                                    if (!std.mem.eql(u8, matching_field_inner, field_value.term_value.?)) {
                                        if (self.reporter) |reporter| {
                                            try reporter.parseOpenCloseMismatch(matching_field_inner, matching_field_location.?, field_value.term_value.?, field_value.location);
                                        }
                                        return error.ParserOpenCloseMismatch;
                                    }
                                } else {
                                    return error.B_match_open_missing;
                                }
                            }
                        },
                        .failures => |failures| {
                            try prev_failures.appendSlice(failures.items);
                            return .{ .failures = prev_failures };
                        },
                    }
                }

                return .{ .success = .{ .result = result, .prev_failures = prev_failures } };
            },
            .Pointer => |pointer| {
                const C = pointer.child;
                if (pointer.size == .One) {
                    const pointer_name = try std.fmt.allocPrint(self.allocator, "{}", .{C});

                    const default: ScanPosition = .{ .offset = 0, .depth = 0 };
                    const old_scan_position = self.const_scan_positions.get(pointer_name) orelse default;
                    const new_scan_position = .{ .offset = self.token_offset, .depth = 0 };
                    
                    try self.const_scan_positions.put(pointer_name, new_scan_position);

                    // std.debug.print("offset {} - token offset - {} - depth {}\n", .{ offset, self.token_offset, depth });

                    if (std.meta.eql(old_scan_position, new_scan_position)) {
                        // self.const_scan_positions = std.StringHashMap(usize).init(self.allocator);
                        return .{ .failures = std.ArrayList(Failure).init(self.allocator) };
                    }

                    switch (try self.parseInner(pointer.child, depth + 1)) {
                        .success => |success| {
                            const result = success.result;
                            const copy = try self.allocator.dupe(@TypeOf(result), &.{result});
                            self.const_scan_positions = std.StringHashMap(ScanPosition).init(self.allocator);
                            return .{ .success = .{ .result = &copy[0], .prev_failures = success.prev_failures } };
                        },
                        .failures => |failures| {
                            return .{ .failures = failures };
                        },
                    }
                } else {
                    var results = std.ArrayList(C).init(self.allocator);

                    var prev_failures = std.ArrayList(Failure).init(self.allocator);

                    while (true) {
                        const prev_offset = self.token_offset;
                        switch (try self.parseInner(C, depth + 1)) {
                            .success => |success| {
                                const result = success.result;
                                try prev_failures.appendSlice(success.prev_failures.items);
                                try results.append(result);
                            },
                            .failures => |failures| {
                                try prev_failures.appendSlice(failures.items);
                                self.token_offset = prev_offset;
                                break;
                            },
                        }
                    }

                    return .{
                        .success = .{
                            .result = results.items,
                            .prev_failures = prev_failures,
                        },
                    };
                }
            },
            .Union => |un| {
                var prev_failures = std.ArrayList(Failure).init(self.allocator);

                inline for (un.fields) |field| {
                    const prev_offset = self.token_offset;
                    switch (try self.parseInner(field.type, depth + 1)) {
                        .success => |success| {
                            try prev_failures.appendSlice(success.prev_failures.items);
                            const result = success.result;
                            const result_type = InnerParseResult(T);
                            const result_union_loc = @typeInfo(result_type).Union.fields[0].type;
                            const result_union = @typeInfo(result_union_loc).Struct.fields[0].type;
                            return .{ .success = .{
                                .result = @unionInit(result_union, field.name, result),
                                .prev_failures = prev_failures,
                            } };
                        },
                        .failures => |failures| {
                            _ = prev_failures.appendSlice(failures.items) catch null;
                            self.token_offset = prev_offset;
                        },
                    }
                }

                return .{ .failures = prev_failures };
            },
            else => {
                unreachable;
            },
        }
    }
}

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: []const Token, reporter: ?*Reporter) !T {
    const const_scan_positions = std.StringHashMap(ScanPosition).init(allocator);
    var parser = Parser{ .allocator = allocator, .tokens = tokens, .reporter = reporter, .const_scan_positions = const_scan_positions };
    switch (try parser.parseInner(T, 0)) {
        .success => |success| {
            return success.result;
        },
        .failures => |failures| {
            if (reporter) |inner_reporter| {
                try inner_reporter.parseFailures(try getFailureOptions(allocator, failures));
            }
            return error.ParserFailed;
        },
    }
}

const Attribute = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

const RelationUnion = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: Separated(V.COMMA, Attribute),
};

test "union_struct" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

    // Attribute 0
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_ty" });

    try tokens.append(.{ .variant = V.COMMA });

    // Attribute 1
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_name" });
    try tokens.append(.{ .variant = V.COLON });
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_ty" });

    var attributes = std.ArrayList(Attribute).init(allocator);

    try attributes.append(.{
        .name = .{ .term_value = "attr0_name" },
        ._0 = .{},
        .ty = .{ .term_value = "attr0_ty" },
    });
    try attributes.append(.{
        .name = .{ .term_value = "attr1_name" },
        ._0 = .{},
        .ty = .{ .term_value = "attr1_ty" },
    });

    const ty = RelationUnion;
    const reporter = try Reporter.init(allocator, "");
    const actual = try parseLeaky(allocator, ty, tokens.items, reporter);
    const expected: ty = .{
        .name = .{ .term_value = "rel0" },
        ._0 = .{},
        .attributes = .{ .sep_items = attributes.items },
    };
    // _ = actual;
    // _ = expected;
    // try pretty.print(allocator, actual, .{});

    try testing.expectEqualDeep(expected, actual);
}

const RelationFlat = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    _1: Terminal(V.EOF),
};

test "encountered wrong token" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

    const ty = RelationFlat;
    // const reporter = try Reporter.init(allocator, "");
    const actual = parseLeaky(allocator, ty, tokens.items, null);

    try testing.expectEqualDeep(error.ParserFailed, actual);
}

test "ran out of tokens" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    try tokens.append(.{ .variant = V.LEFT_BRACE });

    const ty = RelationFlat;
    // const reporter = try Reporter.init(allocator, "");
    const actual = parseLeaky(allocator, ty, tokens.items, null);
    // try pretty.print(allocator, actual, .{});
    try testing.expectEqual(error.ParserFailed, actual);
}

test "success" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const allocator = arena.allocator();
    defer arena.deinit();

    var tokens = std.ArrayList(Token).init(allocator);

    // Relation
    try tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = "rel0",
        .location = .{
            .offset_start = 0,
            .offset_end = 4,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 4,
        },
    });
    try tokens.append(.{
        .variant = V.LEFT_BRACE,
        .location = .{
            .offset_start = 4,
            .offset_end = 5,
            .line_start = 0,
            .line_end = 0,
            .column_start = 4,
            .column_end = 5,
        },
    });

    try tokens.append(.{
        .variant = V.EOF,
        .location = .{
            .offset_start = 5,
            .offset_end = 6,
            .line_start = 0,
            .line_end = 0,
            .column_start = 5,
            .column_end = 6,
        },
    });

    const ty = RelationFlat;
    const expected: ty = .{
        .name = .{ .term_value = "rel0", .location = tokens.items[0].location },
        ._0 = .{ .location = tokens.items[1].location },
        ._1 = .{ .location = tokens.items[2].location },
    };

    const reporter = try Reporter.init(allocator, "");
    const actual = try parseLeaky(allocator, ty, tokens.items, reporter);
    try testing.expectEqualDeep(expected, actual);
}

test "refAllDecls" {
    testing.refAllDecls(@This());
}
