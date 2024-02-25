const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");
const LOC = Location.LOC;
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
    return LOC(struct {
        variant: V = variant,
        term_value: ?[]const u8 = null,
        __findme_is_terminal: void = {},
    });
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
    return LOC(union(enum) {
        some: T,
        none: LOC(struct {}),
    });
}

pub fn SepBy(sep: V, item: type, self: type) type {
    return LOC(union(enum) {
        continuation: LOC(struct {
            start: item,
            _0: Terminal(sep),
            continued: @typeInfo(self).Struct.fields[0].type,
        }),
        base: item,
    });
}

fn getFailureOptions(allocator: std.mem.Allocator, failures: std.ArrayList(Failure)) FailureOptions {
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
                    _ = new_variants.append(failure.expected) catch unreachable;
                    token = failure.found;
                }
            }
        }
    }

    return .{ .expected = new_variants, .found = token };
}

fn parseInner(self: *Parser, comptime G: type) InnerParseResult(G) {
    switch (@typeInfo(G)) {
        .Pointer => |pointer| {
            if (pointer.size == .One) {
                switch (self.parseInner(pointer.child)) {
                    .success => |success| {
                        const result = success.result;
                        const copy = self.allocator.dupe(@TypeOf(result), &.{result}) catch unreachable;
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
    const T = @typeInfo(G).Struct.fields[0].type;

    if (comptime getTerminalVariant(T)) |default_value| {
        if (self.tokens.len > self.token_offset) {
            const token = self.tokens[self.token_offset];
            if (default_value == token.variant) {
                self.token_offset += 1;
                return .{
                    .success = .{
                        .result = .{
                            .loc_value = .{
                                .term_value = token.lexeme,
                            },
                            .location = token.location,
                        },
                        .prev_failures = std.ArrayList(Failure).init(self.allocator),
                    },
                };
            } else {
                var failures = std.ArrayList(Failure).init(self.allocator);
                _ = failures.append(.{
                    .expected = default_value,
                    .found = token,
                }) catch unreachable;
                return .{ .failures = failures };
            }
        } else {
            var failures = std.ArrayList(Failure).init(self.allocator);
            _ = failures.append(.{
                .expected = default_value,
                .found = null,
            }) catch unreachable;
            return .{ .failures = failures };
        }
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: G = .{ .loc_value = undefined, .location = Location.zero };
                var first_field_location: ?Location = null;
                var prev_failures = std.ArrayList(Failure).init(self.allocator);
                inline for (str.fields, 0..) |field, field_index| {
                    switch (self.parseInner(field.type)) {
                        .success => |success| {
                            const field_loc = success.result;
                            _ = prev_failures.appendSlice(success.prev_failures.items) catch unreachable;
                            @field(result.loc_value, field.name) = field_loc;

                            if (field_index == 0) {
                                first_field_location = field_loc.location;
                            }

                            if (field_index == str.fields.len - 1) {
                                // std.debug.print("\n\n\nSUCC: {s} {}\n\n", .{field.name ,result.loc_value});
                                result.location = Location.range(first_field_location.?, field_loc.location);
                            }
                        },
                        .failures => |failures| {
                            _ = prev_failures.appendSlice(failures.items) catch unreachable;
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
                    // @compileError("Slice pointers are not supported - use the union separator pattern instead");
                    var results = std.ArrayList(C).init(self.allocator);

                    var prev_failures = std.ArrayList(Failure).init(self.allocator);

                    var first_item_location: ?Location = null;
                    var last_item_location: ?Location = null;

                    while (true) {
                        const prev_offset = self.token_offset;
                        switch (self.parseInner(C)) {
                            .success => |success| {
                                const result = success.result;
                                _ = prev_failures.appendSlice(success.prev_failures.items) catch unreachable;
                                if (first_item_location) |_| {} else {
                                    first_item_location = result.location;
                                }
                                last_item_location = result.location;

                                _ = results.append(result) catch unreachable;
                            },
                            .failures => |failures| {
                                _ = prev_failures.appendSlice(failures.items) catch unreachable;
                                self.token_offset = prev_offset;
                                break;
                            },
                        }
                    }

                    var result_location = Location.zero;
                    if (first_item_location) |inner_first_item_location| {
                        result_location = Location.range(inner_first_item_location, last_item_location.?);
                    }

                    return .{
                        .success = .{
                            .result = .{ .loc_value = results.items, .location = result_location },
                            .prev_failures = prev_failures,
                        },
                    };
                }
            },
            .Union => |un| {
                var prev_failures = std.ArrayList(Failure).init(self.allocator);

                inline for (un.fields) |field| {
                    const prev_offset = self.token_offset;
                    switch (self.parseInner(field.type)) {
                        .success => |success| {
                            _ = prev_failures.appendSlice(success.prev_failures.items) catch unreachable;
                            const result = success.result;
                            const result_type = InnerParseResult(G);
                            const result_union_loc = @typeInfo(result_type).Union.fields[0].type;
                            const result_union = @typeInfo(result_union_loc).Struct.fields[0].type;
                            const result_result = @typeInfo(result_union).Struct.fields[0].type;
                            return .{ .success = .{
                                .result = .{ .loc_value = @unionInit(result_result, field.name, result) },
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

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: []const Token) ParseResult(T) {
    var parser = Parser{ .allocator = allocator, .tokens = tokens };
    switch (parser.parseInner(T)) {
        .success => |success| {
            return .{ .success_result = success.result };
        },
        .failures => |failures| {
            return .{ .failure_options = getFailureOptions(allocator, failures) };
        },
    }
}

const Attribute = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
});

const AttributeUnion = LOC(union(enum) {
    continuation: LOC(struct {
        start: Attribute,
        _0: Terminal(V.COMMA),
        continued: *const AttributeUnion,
    }),
    base: Attribute,
});

const RelationUnion = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: AttributeUnion,
});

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

    const attribute2 = .{
        .loc_value = .{
            .name = .{ .loc_value = .{ .term_value = "attr1_name" } },
            // .name = .{ .loc_value = .{ .term_value = null } },
            ._0 = .{ .loc_value = .{} },
            .ty = .{ .loc_value = .{ .term_value = "attr1_ty" } },
        },
    };

    const attribute1 = .{
        .loc_value = .{
            .name = .{ .loc_value = .{ .term_value = "attr0_name" } },
            ._0 = .{ .loc_value = .{} },
            .ty = .{ .loc_value = .{ .term_value = "attr0_ty" } },
        },
    };

    // _ = attribute1;
    // _ = attribute2;

    const attribute0 = .{
        .loc_value = .{
            .continuation = .{
                .loc_value = .{
                    .start = attribute1,
                    ._0 = .{ .loc_value = .{} },
                    .continued = &.{
                        .loc_value = .{
                            .base = attribute2,
                        },
                    },
                },
            },
        },
    };
    // _ = attribute0;

    // const ty = PtrLOC.apply(RelationUnion);
    const ty = RelationUnion;
    const actual = parseLeaky(allocator, ty, tokens.items);
    const expected: ParseResult(ty) = .{
        .success_result = .{
            .loc_value = .{
                .name = .{ .loc_value = .{ .term_value = "rel0" } },
                ._0 = .{ .loc_value = .{} },
                .attributes = attribute0,
            },
        },
    };
    // _ = actual;
    // _ = expected;
    // try pretty.print(allocator, actual, .{});

    try testing.expectEqualDeep(expected, actual);
}

const RelationFlat = LOC(struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    _1: Terminal(V.EOF),
});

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
