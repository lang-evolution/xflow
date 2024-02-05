const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const LexicalError = @import("./LexicalError.zig");
const Location = @import("./Location.zig");

const Scanner = @This();

alloc: std.mem.Allocator,
input: []const u8,
tokens: std.ArrayList(Token),
lexical_errors: std.ArrayList(LexicalError),
offset: u64 = 0,
line: u64 = 0,
column: u64 = 0,

offset_start: u64 = 0,
column_start: u64 = 0,

pub fn init(alloc: std.mem.Allocator, input: []const u8) Scanner {
    var scanner = Scanner{
        .alloc = alloc,
        .input = input,
        .tokens = std.ArrayList(Token).init(alloc),
        .lexical_errors = std.ArrayList(LexicalError).init(alloc),
        .offset = 0,
        .line = 0,
        .column = 0,
    };

    scanner.scan();

    return scanner;
}

fn current_location(self: *Scanner) Location {
    return .{
        .offset_start = self.offset_start,
        .offset_end = self.offset + 1,
        .line_start = self.line,
        .line_end = self.line,
        .column_start = self.column_start,
        .column_end = self.column + 1,
    };
}

fn append_token(self: *Scanner, variant: Token.Variant) void {
    _ = self.tokens.append(.{
        .variant = variant,
        .lexeme = null,
        .location = self.current_location(),
    }) catch null;
}

fn append_error(self: *Scanner, invalid_char: u8) void {
    _ = self.lexical_errors.append(.{
        .invalid_char = invalid_char,
        .location = self.current_location(),
    }) catch null;
}

fn reached_end(self: *Scanner) bool {
    return self.offset >= self.input.len;
}

fn reached_peek_end(self: *Scanner) bool {
    return self.offset + 1 >= self.input.len;
}

fn advance_to_next_char(self: *Scanner) void {
    const was_newline = !self.reached_end() and self.input[self.offset] == '\n';

    self.offset += 1;
    self.column += 1;

    if (was_newline) {
        self.line += 1;
        self.column = 0;
    }
}

fn match_next(self: *Scanner, char: u8) bool {
    if (self.reached_end()) {
        return false;
    } else if (self.input[self.offset + 1] == char) {
        self.advance_to_next_char();
        return true;
    } else {
        return false;
    }
}

pub fn valid_identifier_first_char(c: u8) bool {
    return switch (c) {
        '_', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

pub fn valid_identifier_tail_char(c: u8) bool {
    return switch (c) {
        '_', '0'...'9', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

fn identifier(self: *Scanner) void {
    while (!self.reached_peek_end() and valid_identifier_tail_char(self.input[self.offset + 1])) {
        self.advance_to_next_char();
    }

    _ = self.tokens.append(.{
        .variant = Token.Variant.IDENTIFIER,
        .lexeme = self.input[self.offset_start..self.offset + 1],
        .location = self.current_location(),
    }) catch null;
}

fn scan_token(self: *Scanner) void {
    const c = self.input[self.offset];

    switch (c) {
        '@' => self.append_token(Token.Variant.AT),
        ':' => {
            if (self.match_next('-')) {
                self.append_token(Token.Variant.CLAUSE_IMPLIES);
            } else {
                self.append_token(Token.Variant.COLON);
            }
        },
        '.' => self.append_token(Token.Variant.DOT),
        '(' => self.append_token(Token.Variant.LEFT_BRACE),
        ')' => self.append_token(Token.Variant.RIGHT_BRACE),
        ',' => self.append_token(Token.Variant.COMMA),
        ' ', '\r', '\t', '\n' => {},
        else => {
            if (valid_identifier_first_char(c)) {
                self.identifier();
            } else {
                self.append_error(c);
            }
        },
    }

    self.advance_to_next_char();
}

fn scan(self: *Scanner) void {
    while (!self.reached_end()) {
        self.offset_start = self.offset;
        self.column_start = self.column;

        self.scan_token();
    }

    self.offset_start = self.offset;
    self.column_start = self.column;

    self.append_token(Token.Variant.EOF);
}

test "Correct Single Char Tokens" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = Token.Variant.AT,
        .lexeme = null,
        .location = .{
            .offset_start = 0,
            .offset_end = 1,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 1,
        },
    });
    try expected.append(.{
        .variant = Token.Variant.EOF,
        .lexeme = null,
        .location = .{
            .offset_start = 1,
            .offset_end = 2,
            .line_start = 0,
            .line_end = 0,
            .column_start = 1,
            .column_end = 2,
        },
    });

    try testing.expectEqualDeep(expected, Scanner.init(alloc, "@").tokens);
}

test "Invalid Char" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(LexicalError).init(alloc);
    try expected.append(.{
        .invalid_char = '%',
        .location = .{
            .offset_start = 0,
            .offset_end = 1,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 1,
        },
    });

    try testing.expectEqualDeep(expected, Scanner.init(alloc, "%").lexical_errors);
}

test "Token with length two" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = Token.Variant.CLAUSE_IMPLIES,
        .lexeme = null,
        .location = .{
            .offset_start = 0,
            .offset_end = 2,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 2,
        },
    });
    try expected.append(.{
        .variant = Token.Variant.EOF,
        .lexeme = null,
        .location = .{
            .offset_start = 2,
            .offset_end = 3,
            .line_start = 0,
            .line_end = 0,
            .column_start = 2,
            .column_end = 3,
        },
    });

    try testing.expectEqualDeep(expected, Scanner.init(alloc, ":-").tokens);
}

test "Identifier" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = Token.Variant.IDENTIFIER,
        .lexeme = "Valid22",
        .location = .{
            .offset_start = 0,
            .offset_end = 7,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 7,
        },
    });
    try expected.append(.{
        .variant = Token.Variant.EOF,
        .lexeme = null,
        .location = .{
            .offset_start = 7,
            .offset_end = 8,
            .line_start = 0,
            .line_end = 0,
            .column_start = 7,
            .column_end = 8,
        },
    });

    try testing.expectEqualDeep(expected, Scanner.init(alloc, "Valid22").tokens);
}

test "Identifier of only a single char" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = Token.Variant.IDENTIFIER,
        .lexeme = "V",
        .location = .{
            .offset_start = 0,
            .offset_end = 1,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 1,
        },
    });
    try expected.append(.{
        .variant = Token.Variant.EOF,
        .lexeme = null,
        .location = .{
            .offset_start = 1,
            .offset_end = 2,
            .line_start = 0,
            .line_end = 0,
            .column_start = 1,
            .column_end = 2,
        },
    });

    try testing.expectEqualDeep(expected, Scanner.init(alloc, "V").tokens);
}
