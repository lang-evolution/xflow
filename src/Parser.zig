const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");
const pretty = @import("pretty");

allocator: std.mem.Allocator,
tokens: []const Token,
token_offset: usize = 0,
depth: usize = 0,

const Parser = @This();

pub const Failure = struct {
    expected: V,
    found: ?Token,
};

pub const FailureOptions = struct {
    expected: std.ArrayList(V),
    found: ?Token,
};

pub fn ParseResult(comptime T: type) type {
    return union(enum) {
        success_result: T,
        failure_options: FailureOptions,
    };
}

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
        __findme_is_terminal: void = {},
    };
}

pub fn getTerminalVariant(comptime T: type) ?V {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            for (str.fields) |field| {
                if (std.mem.eql(u8, field.name, "__findme_is_terminal")) {
                    const terminal: T = .{};
                    return terminal.variant;
                }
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

pub fn Separated(comptime sep: V, comptime T: type) type {
    return struct {
        sep_items: []T = &.{},
        __findme_sep: V = sep,
    };
}

pub fn getSeparator(comptime T: type) ?V {
    switch (@typeInfo(T)) {
        .Struct => |str| {
            for (str.fields) |field| {
                if (std.mem.eql(u8, field.name, "__findme_sep")) {
                    const separated: T = .{};
                    return separated.__findme_sep;
                }
            }
        },
        else => {},
    }

    return null;
}

// pub fn SepBy(sep: V, item: type, self: type) type {
//     return LOC(union(enum) {
//         continuation: LOC(struct {
//             start: item,
//             _0: Terminal(sep),
//             continued: @typeInfo(self).Struct.fields[0].type,
//         }),
//         base: item,
//     });
// }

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

fn parseInner(self: *Parser, comptime T: type) error{OutOfMemory}!InnerParseResult(T) {
    switch (@typeInfo(T)) {
        .Pointer => |pointer| {
            if (pointer.size == .One) {
                switch (try self.parseInner(pointer.child)) {
                    .success => |success| {
                        const result = success.result;
                        const copy = try self.allocator.dupe(@TypeOf(result), &.{result});
                        return .{ .success = .{ .result = &copy[0], .prev_failures = success.prev_failures } };
                    },
                    .failures => |failures| {
                        return .{ .failures = failures };
                    },
                }
            } else {
                @compileError("Slice pointers are not supported at this stage");
            }
        },
        else => {},
    }

    if (comptime getSeparator(T)) |separator| {
        const arr_type = @typeInfo(T).Struct.fields[0].type;
        const item_type = @typeInfo(arr_type).Pointer.child;

        var results = std.ArrayList(item_type).init(self.allocator);

        var prev_failures = std.ArrayList(Failure).init(self.allocator);

        while (true) {
            const prev_offset = self.token_offset;
            switch (try self.parseInner(item_type)) {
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
            switch (try self.parseInner(Terminal(separator))) {
                .success => |success| {
                    try prev_failures.appendSlice(success.prev_failures.items);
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
                .result = .{ .sep_items = results.items },
                .prev_failures = prev_failures,
            },
        };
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
                inline for (str.fields) |field| {
                    switch (try self.parseInner(field.type)) {
                        .success => |success| {
                            const field_loc = success.result;
                            try prev_failures.appendSlice(success.prev_failures.items);
                            @field(result, field.name) = field_loc;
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
                    @compileError("Reference Pointers should not exist at this stage. Look above for pointer handling code.");
                } else {
                    var results = std.ArrayList(C).init(self.allocator);

                    var prev_failures = std.ArrayList(Failure).init(self.allocator);

                    while (true) {
                        const prev_offset = self.token_offset;
                        switch (self.parseInner(C)) {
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
                    switch (try self.parseInner(field.type)) {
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

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: []const Token) !ParseResult(T) {
    var parser = Parser{ .allocator = allocator, .tokens = tokens };
    switch (try parser.parseInner(T)) {
        .success => |success| {
            return .{ .success_result = success.result };
        },
        .failures => |failures| {
            return .{ .failure_options = try getFailureOptions(allocator, failures) };
        },
    }
}

const Attribute = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

// const AttributeUnion = union(enum) {
//     continuation: struct {
//         start: Attribute,
//         _0: Terminal(V.COMMA),
//         continued: *const AttributeUnion,
//     },
//     base: Attribute,
// };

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
    const actual = try parseLeaky(allocator, ty, tokens.items);
    const expected: ParseResult(ty) = .{
        .success_result = .{
            .name = .{ .term_value = "rel0" },
            ._0 = .{},
            .attributes = .{ .sep_items = attributes.items },
        },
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
    const actual = parseLeaky(allocator, ty, tokens.items);

    var expected_var = std.ArrayList(V).init(allocator);
    try expected_var.append(V.EOF);

    const failure_options = .{
        .expected = expected_var,
        .found = tokens.items[2],
    };

    const expected = ParseResult(ty){ .failure_options = failure_options };
    try testing.expectEqualDeep(expected, actual);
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
    const actual = parseLeaky(allocator, ty, tokens.items);
    var failures = std.ArrayList(Failure).init(allocator);
    try failures.append(.{
        .expected = V.EOF,
        .found = null,
    });
    const expected = InnerParseResult(ty){ .failures = failures };
    _ = actual;
    _ = expected;
    // try pretty.print(allocator, actual, .{});
    // try testing.expectEqualDeep(expected, actual);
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
    const expected: ParseResult(ty) = .{
        .success_result = .{
            .loc_value = .{
                .name = .{
                    .loc_value = .{ .term_value = "rel0" },
                    .location = tokens.items[0].location,
                },
                ._0 = .{
                    .loc_value = .{},
                    .location = tokens.items[1].location,
                },
                ._1 = .{
                    .loc_value = .{},
                    .location = tokens.items[2].location,
                },
            },
            .location = .{
                .offset_start = 0,
                .offset_end = 6,
                .line_start = 0,
                .line_end = 0,
                .column_start = 0,
                .column_end = 6,
            },
        },
    };

    const actual = parseLeaky(allocator, ty, tokens.items);
    try testing.expectEqualDeep(expected, actual);
}

test "refAllDecls" {
    testing.refAllDecls(@This());
}
