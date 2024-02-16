const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");
const RecursiveLOC = @import("./RecursiveLOC.zig");

allocator: std.mem.Allocator,
tokens: []const Token,
token_offset: usize = 0,
depth: usize = 0,

const Parser = @This();

pub const Failure = struct {
    expected: []const V,
    found: ?Token,
};

pub fn ParseResult(comptime T: type) type {
    return union(enum) {
        success: T,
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
        .Struct => |str| if (str.fields.len > 0) {
            if (str.fields[0].default_value) |default_value| {
                const typed_default_value = @as(*str.fields[0].type, @constCast(@ptrCast(default_value))).*;
                if (Terminal(typed_default_value) == T) {
                    return typed_default_value;
                }
            }
        },

        else => {},
    }

    return null;
}

fn parseInner(self: *Parser, comptime G: type) ParseResult(G) {
    // @compileLog(G);
    // switch(@typeInfo(G)) {
    //     .Pointer => |ptr| {
    //         switch(self.parseInner(ptr.child)) {
    //             .success => |result| {
    //                 return .{ .success = @alignCast(&result) };
    //             },
    //             .failure => |failure| {
    //                return .{ .failure = failure };
    //             },
    //         }
    //     },
    //     else => {},
    // }

    const T = @typeInfo(G).Struct.fields[0].type;
    if (comptime getTerminalDefault(T)) |default_value| {
        if (self.tokens.len > self.token_offset) {
            const token = self.tokens[self.token_offset];
            if (default_value == token.variant) {
                self.token_offset += 1;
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
        // @compileLog(T);
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: G = .{ .loc_value = undefined, .location = Location.zero };

                var first_field_location: ?Location = null;
                inline for (str.fields, 0..) |field, field_index| {
                    switch (self.parseInner(field.type)) {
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
                std.debug.print("\n\nsize : {}", .{pointer.size});
                if (pointer.size == .One) {
                    std.debug.print("\n\n\n\n\nasdf\n\n\n\n\n", .{});

                    // @compileError("Does not support pointers");
                    const parse_result = self.parseInner(C);
                    _ = parse_result;

                    return .{ .failure = .{ .expected = &.{}, .found = null } };
                    // switch (parse_result) {
                    //     .success => |result| {
                    //         // @compileLog(@typeInfo(@TypeOf(result.loc_value)));
                    //         // @compileLog(@typeInfo(*const Parser.AttributeUnion));
                    //         // const loc_value: *const Parser.AttributeUnion = result.loc_value;
                    //         // const loc_value: *Parser.AttributeUnion = undefined;
                    //         return .{ .success = .{ .loc_value = undefined, .location = result.location } };
                    //     },
                    //     .failure => |failure| {
                    //         return .{ .failure = failure };
                    //     },
                    // }
                } else {
                    var results = std.ArrayList(C).init(self.allocator);

                    var first_item_location: ?Location = null;
                    var last_item_location: ?Location = null;

                    while (true) {
                        const prev_offset = self.token_offset;
                        switch (self.parseInner(C)) {
                            .success => |result| {
                                if (first_item_location) |_| {} else {
                                    first_item_location = result.location;
                                }
                                last_item_location = result.location;

                                _ = results.append(result) catch null;
                            },
                            .failure => |failure| {
                                _ = failure;
                                self.token_offset = prev_offset;
                                break;
                            },
                        }
                    }

                    var result_location = Location.zero;
                    if (first_item_location) |inner_first_item_location| {
                        result_location = Location.range(inner_first_item_location, last_item_location.?);
                    }

                    return .{ .success = .{ .loc_value = results.items, .location = result_location } };
                }
            },
            .Union => |un| {
                var last_failure: ?Failure = null;

                inline for (un.fields) |field| {
                    switch (self.parseInner(field.type)) {
                        .success => |result| {
                            const result_type = ParseResult(G);
                            const result_union_loc = @typeInfo(result_type).Union.fields[0].type;
                            const result_union = @typeInfo(result_union_loc).Struct.fields[0].type;
                            return .{ .success = .{ .loc_value = @unionInit(result_union, field.name, result) } };
                        },
                        .failure => |failure| {
                            last_failure = failure;
                        },
                    }
                }

                return .{ .failure = last_failure.? };
            },
            else => {
                unreachable;
            },
        }
    }
}

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: []const Token) ParseResult(T) {
    var parser = Parser{ .allocator = allocator, .tokens = tokens };
    return parser.parseInner(T);
}

const Attribute = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.COLON),
    ty: Terminal(V.IDENTIFIER),
};

const AttributeUnion = union(enum) {
    continuation: struct {
        start: Attribute,
        _0: Terminal(V.COMMA),
        continued: *const AttributeUnion,
    },
    base: Attribute,
};

const RelationUnion = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    attributes: AttributeUnion,
};

pub fn prettyPrintType(comptime T: type) []const u8 {
    var output: []const u8 = "";

    switch (@typeInfo(T)) {
        .Struct => |str| {
            inline for (str.fields) |field| {
                output = output ++ " " ++ field.name ++ ": (" ++ prettyPrintType(field.type) ++ ")";
            }
        },
        .Union => |uni| {
            inline for (uni.fields) |field| {
                output = output ++ " " ++ field.name ++ ": (" ++ prettyPrintType(field.type) ++ ")";
            }
        },
        .Pointer => |ptr| {
            _ = ptr;
            return "ptr";
        },
        else => {
            return @typeName(T);
        },
    }

    return output;
}

fn printAttribute(attribute: anytype) void {
    std.debug.print("\nAT: {s} - {s}", .{ attribute.loc_value.name.loc_value.term_value.?, attribute.loc_value.ty.loc_value.term_value.? });
}

fn printAttributeUnion(attribute_union: anytype) void {
    switch (attribute_union.loc_value) {
        .base => |attribute| printAttribute(attribute),
        .continuation => |continuation| {
            std.debug.print("\nCT", .{});
            printAttribute(continuation.loc_value.start);

            // const val = continuation.loc_value.continued.*;
            // @compileLog(@typeInfo(@TypeOf(val.loc_value)).Union.fields);

            // const f = @typeInfo(applyLocation(AttributeUnion)).Struct.fields;
            // const g = @typeInfo(f[0].type).Union.fields;

            // const a = comptime prettyPrintType(applyLocation(AttributeUnion));
            // const b = comptime prettyPrintType(@TypeOf(val));

            // @compileLog(a);
            // @compileLog(b);

            // @compileLog(comptime std.mem.eql(u8, a, b));

            // std.debug.print("\n{any}\n", .{@typeInfo(@TypeOf(continuation.loc_value))});
            std.debug.print("\n{s}\n", .{@typeName(RecursiveLOC.apply(Attribute))});
            // printAttributeUnion(val);
        },
    }
    // _ = attribute_union;
}

fn printRelationUnion(relation_union: ParseResult(RelationUnion)) void {
    std.debug.print("\n\n", .{});
    std.debug.print("\nRU: {s}", .{relation_union.success.loc_value.name.loc_value.term_value.?});
    printAttributeUnion(relation_union.success.loc_value.attributes);
    std.debug.print("\n\n", .{});
}

test "union struct" {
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

    const actual = parseLeaky(allocator, RecursiveLOC.apply(RelationUnion), tokens.items);
    const expected = .{
        .success = .{
            .loc_value = .{
                .name = .{ .loc_value = .{ .term_value = "rel0" } },
                ._0 = .{ .loc_value = .{} },
                .attributes = attribute0,
            },
        },
    };
    _ = actual;
    _ = expected;

    // printRelationUnion(expected);
    // printRelationUnion(actual);

    // try testing.expectEqualDeep(expected, actual);
}

// const AttributeSlice = struct {
//     name: Terminal(V.IDENTIFIER),
// };

// const RelationSlice = struct {
//     name: Terminal(V.IDENTIFIER),
//     _0: Terminal(V.LEFT_BRACE),
//     attributes: []const AttributeSlice,
// };

// test "nested struct" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const allocator = arena.allocator();
//     defer arena.deinit();

//     var tokens = std.ArrayList(Token).init(allocator);

//     // Relation
//     try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
//     try tokens.append(.{ .variant = V.LEFT_BRACE });

//     // Attributes
//     try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr0" });
//     try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "attr1" });

//     const attribute0 = .{
//         .loc_value = .{
//             .name = .{ .loc_value = .{ .term_value = "attr0" } },
//         },
//     };

//     const attribute1 = .{
//         .loc_value = .{
//             .name = .{ .loc_value = .{ .term_value = "attr1" } },
//         },
//     };

//     const actual = parseLeaky(allocator, RelationSlice, tokens.items);
//     const expected = ParseResult(RelationSlice){
//         .success = .{
//             .loc_value = .{
//                 .name = .{ .loc_value = .{ .term_value = "rel0" } },
//                 ._0 = .{ .loc_value = .{} },
//                 .attributes = .{ .loc_value = &.{ attribute0, attribute1 } },
//             },
//         },
//     };
//     try testing.expectEqualDeep(expected, actual);
// }

// const RelationFlat = struct {
//     name: Terminal(V.IDENTIFIER),
//     _0: Terminal(V.LEFT_BRACE),
//     _1: Terminal(V.EOF),
//     // attributes: []const Attribute,
// };

// test "encountered wrong token" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const allocator = arena.allocator();
//     defer arena.deinit();

//     var tokens = std.ArrayList(Token).init(allocator);

//     // Relation
//     try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
//     try tokens.append(.{ .variant = V.LEFT_BRACE });
//     try tokens.append(.{ .variant = V.LEFT_BRACE });

//     const actual = parseLeaky(allocator, RelationFlat, tokens.items);
//     const expected = ParseResult(RelationFlat){
//         .failure = .{
//             .expected = &.{V.EOF},
//             .found = tokens.items[2],
//         },
//     };
//     try testing.expectEqualDeep(expected, actual);
// }

// test "ran out of tokens" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const allocator = arena.allocator();
//     defer arena.deinit();

//     var tokens = std.ArrayList(Token).init(allocator);

//     // Relation
//     try tokens.append(.{ .variant = V.IDENTIFIER, .lexeme = "rel0" });
//     try tokens.append(.{ .variant = V.LEFT_BRACE });

//     const actual = parseLeaky(allocator, RelationFlat, tokens.items);
//     const expected = ParseResult(RelationFlat){
//         .failure = .{
//             .expected = &.{V.EOF},
//             .found = null,
//         },
//     };
//     try testing.expectEqualDeep(expected, actual);
// }

// test "success" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const allocator = arena.allocator();
//     defer arena.deinit();

//     var tokens = std.ArrayList(Token).init(allocator);

//     // Relation
//     try tokens.append(.{
//         .variant = V.IDENTIFIER,
//         .lexeme = "rel0",
//         .location = .{
//             .offset_start = 0,
//             .offset_end = 4,
//             .line_start = 0,
//             .line_end = 0,
//             .column_start = 0,
//             .column_end = 4,
//         },
//     });
//     try tokens.append(.{
//         .variant = V.LEFT_BRACE,
//         .location = .{
//             .offset_start = 4,
//             .offset_end = 5,
//             .line_start = 0,
//             .line_end = 0,
//             .column_start = 4,
//             .column_end = 5,
//         },
//     });

//     try tokens.append(.{
//         .variant = V.EOF,
//         .location = .{
//             .offset_start = 5,
//             .offset_end = 6,
//             .line_start = 0,
//             .line_end = 0,
//             .column_start = 5,
//             .column_end = 6,
//         },
//     });

//     const expected: ParseResult(RelationFlat) = .{
//         .success = .{
//             .loc_value = .{
//                 .name = .{
//                     .loc_value = .{ .term_value = "rel0" },
//                     .location = tokens.items[0].location,
//                 },
//                 ._0 = .{
//                     .loc_value = .{},
//                     .location = tokens.items[1].location,
//                 },
//                 ._1 = .{
//                     .loc_value = .{},
//                     .location = tokens.items[2].location,
//                 },
//             },
//             .location = .{
//                 .offset_start = 0,
//                 .offset_end = 6,
//                 .line_start = 0,
//                 .line_end = 0,
//                 .column_start = 0,
//                 .column_end = 6,
//             },
//         },
//     };

//     const actual = parseLeaky(allocator, RelationFlat, tokens.items);
//     try testing.expectEqualDeep(expected, actual);
// }

test "refAllDecls" {
    testing.refAllDecls(@This());
}
