const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
tokens: []const Token,
current_token: usize = 0,

const Parser = @This();

pub const Failure = struct {
    expected: []const V,
    found: ?Token,
};

pub fn ParseResult(comptime T: type) type {
    return union(enum) {
        success: Location.DeepApplyLOC(T),
        failure: Failure,
    };
}

fn Terminal(comptime variant: V) type {
    return struct {
        variant: V = variant,
        term_value: ?[]const u8 = null,
    };
}

pub fn getTerminalDefault(comptime T: type) ?V {
    switch (@typeInfo(T)) {
        .Struct => |str| if (str.fields[0].default_value) |default_value| {
            const typed_default_value = @as(*str.fields[0].type, @constCast(@ptrCast(default_value))).*;
            if (Terminal(typed_default_value) == T) {
                return typed_default_value;
            }
        },
        else => {},
    }

    return null;
}

fn parseInner(self: *Parser, comptime T: type) !ParseResult(T) {
    if (comptime getTerminalDefault(T)) |default_value| {
        if (self.tokens.len > self.current_token) {
            const token = self.tokens[self.current_token];
            if (default_value == token.variant) {
                self.current_token += 1;
                return .{
                    .success = .{
                        .loc_value = .{
                            .term_value = token.lexeme,
                        },
                        .location = token.location,
                    },
                };
            } else {
                return .{
                    .failure = .{
                        .expected = &.{default_value},
                        .found = token,
                    },
                };
            }
        } else {
            return .{
                .failure = .{
                    .expected = &.{default_value},
                    .found = null,
                },
            };
        }
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: Location.DeepApplyLOC(T) = .{ .loc_value = undefined, .location = Location.zero };

                var first_field_location: ?Location = null;
                inline for (str.fields, 0..) |field, field_index| {
                    switch (try self.parseInner(field.type)) {
                        .success => |field_loc| {
                            @field(result.loc_value, field.name) = field_loc;

                            if (field_index == 0) {
                                first_field_location = field_loc.location;
                            }

                            if (field_index == str.fields.len - 1) {
                                result.location = Location.range(first_field_location.?, field_loc.location);
                            }
                        },
                        .failure => |failure| {
                            return .{ .failure = failure };
                        },
                    }
                }

                return .{ .success = result };
            },
            .Pointer => |pointer| {
                const C = pointer.child;
                
                while (true) {
                    switch(try self.parseInner(C)) {
                    }
                }
                
                unreachable;
                // @compileLog(pointer, C);
            },
            else => {
                unreachable;
            },
        }
    }
}

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: []const Token) !ParseResult(T) {
    var parser = Parser{ .allocator = allocator, .tokens = tokens };
    return try parser.parseInner(T);
}

// const Attribute = union(enum) {
//     _0: struct {
//         *Attribute,
//         V = V.COMMA,
//         *Attribute,
//     },
//     _1: struct {
//         V = V.IDENTIFIER,
//         V = V.COLON,
//         V = V.IDENTIFIER,
//     },
// };

const AttributeSlice = struct {
    name: Terminal(V.IDENTIFIER),
};

const RelationSlice = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: []const AttributeSlice,
};

test "nested struct" {
    // var arena = std.heap.ArenaAllocator.init(testing.allocator);
    // const allocator = arena.allocator();
    // defer arena.deinit();

    // var tokens = std.ArrayList(Token).init(allocator);

    // // Relation
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
    // try tokens.append(.{ .variant = V.LEFT_BRACE });

    // // Attributes
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0" });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1" });

    // const attribute0 = Location.DeepApplyLOC(AttributeSlice){
    //     .loc_value = .{
    //         .name = .{ .loc_value = .{ .term_value = "attr0" } },
    //     },
    // };

    // const attribute1 = Location.DeepApplyLOC(AttributeSlice){
    //     .loc_value = .{
    //         .name = .{ .loc_value = .{ .term_value = "attr0" } },
    //     },
    // };

    // const actual = try parseLeaky(allocator, RelationSlice, tokens);
    // const expected = ParseResult(RelationSlice){
    //     .success = .{
    //         .loc_value = .{
    //             .name = .{ .loc_value = .{ .term_value = "rel0" } },
    //             ._0 = .{ .loc_value = .{} },
    //             .attributes = .{
    //                 .loc_value = &.{ attribute0, attribute1 },
    //                 // .loc_value = &.{
    //                 //     .loc_value = .{ .term_value = "rel0" },
    //                 // },
    //             },
    //         },
    //     },
    // };
    // try testing.expectEqualDeep(expected, actual);
}

const RelationFlat = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    _1: Terminal(V.EOF),
    // attributes: []const Attribute,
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

    const actual = try parseLeaky(allocator, RelationFlat, tokens.items);
    const expected = ParseResult(RelationFlat){
        .failure = .{
            .expected = &.{V.EOF},
            .found = tokens.items[2],
        },
    };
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

    const actual = try parseLeaky(allocator, RelationFlat, tokens.items);
    const expected = ParseResult(RelationFlat){
        .failure = .{
            .expected = &.{V.EOF},
            .found = null,
        },
    };
    try testing.expectEqualDeep(expected, actual);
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

    // // Attribute 0
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0_type" });

    // // Attribute Separator
    // try tokens.append(.{ .variant = V.COMMA });

    // // Attribute 1
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_name" });
    // try tokens.append(.{ .variant = V.COLON });
    // try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1_type" });

    // // // Relation continued
    // try tokens.append(.{ .variant = V.RIGHT_BRACE });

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

    const expected: ParseResult(RelationFlat) = .{
        .success = .{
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

    const actual = try parseLeaky(allocator, RelationFlat, tokens.items);
    try testing.expectEqualDeep(expected, actual);
}
