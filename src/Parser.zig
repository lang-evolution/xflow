const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const V = Token.Variant;
const Location = @import("./Location.zig");

allocator: std.mem.Allocator,
rem_tokens: std.ArrayList(Token),

const Parser = @This();

fn Terminal(comptime variant: V) type {
    return struct {
        variant: V = variant,
        value: ?[]const u8 = null,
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

fn parseInner(self: *Parser, comptime T: type) !Location.DeepApplyLOC(T) {
    if (comptime getTerminalDefault(T)) |default_value| {
        if (self.rem_tokens.popOrNull()) |token| {
            if (default_value == token.variant) {
                return .{
                    .value = Terminal(default_value){
                        .value = token.lexeme,
                    },
                    .location = token.location,
                };
            } else {
                return error.ParseFailed;
            }
        } else {
            return error.OutOfTokens;
        }
    } else {
        switch (@typeInfo(T)) {
            .Struct => |str| {
                var result: Location.DeepApplyLOC(T) = .{ .value = undefined, .location = Location.zero };

                var first_field_location: ?Location = null;
                inline for (str.fields, 0..) |field, field_index| {
                    const field_loc = try self.parseInner(field.type);
                    @field(result.value, field.name) = field_loc;

                    if (field_index == 0) {
                        first_field_location = field_loc.location;
                    }

                    if (field_index == str.fields.len - 1) {
                        result.location = Location.range(first_field_location.?, field_loc.location);
                    }
                }

                return result;
            },
            else => {
                unreachable;
            },
        }
    }
}

pub fn parseLeaky(allocator: std.mem.Allocator, comptime T: type, tokens: std.ArrayList(Token)) !Location.DeepApplyLOC(T) {
    var parser = Parser{ .allocator = allocator, .rem_tokens = tokens };
    std.mem.reverse(Token, parser.rem_tokens.items);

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

const Relation = struct {
    name: Terminal(V.IDENTIFIER),
    _0: Terminal(V.LEFT_BRACE),
    _1: Terminal(V.EOF),
    // attributes: []const Attribute,
};

test {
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

    const expected: Location.DeepApplyLOC(Relation) = .{
        .value = .{
            .name = .{
                .value = .{ .value = "rel0" },
                .location = tokens.items[0].location,
            },
            ._0 = .{
                .value = .{},
                .location = tokens.items[1].location,
            },
            ._1 = .{
                .value = .{},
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
    };
    const actual = try parseLeaky(allocator, Relation, tokens);
    try testing.expectEqualDeep(expected, actual);
}
