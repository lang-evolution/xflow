const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const LexicalError = @import("./LexicalError.zig");

const Scanner = @This();

alloc: std.mem.Allocator,
input: []const u8,
tokens: std.ArrayList(Token),
lexical_errors: std.ArrayList(LexicalError),
offset: u64 = 0,
line: u64 = 0,
column: u64 = 0,

start_offset: u64 = 0,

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

pub fn append_token(self: *Scanner, variant: Token.Variant) void {
    _ = self.tokens.append(.{
        .variant = variant,
        .lexeme = null,
        .location = .{
            .offset_start = self.offset,
            .offset_end = self.offset + 1,
            .line_start = self.line,
            .line_end = self.line,
            .column_start = self.column,
            .column_end = self.column + 1,
        },
    }) catch null;
}

pub fn append_error(self: *Scanner, invalid_char: u8) void {
    _ = self.lexical_errors.append(.{
        .invalid_char = invalid_char,
        .location = .{
            .offset_start = self.offset,
            .offset_end = self.offset + 1,
            .line_start = self.line,
            .line_end = self.line,
            .column_start = self.column,
            .column_end = self.column + 1,
        },
    }) catch null;
}

pub fn scan_token(self: *Scanner) void {
    const c = self.input[self.offset];

    switch (c) {
        '@' => self.append_token(Token.Variant.AT),
        ':' => self.append_token(Token.Variant.COLON),
        '.' => self.append_token(Token.Variant.DOT),
        '(' => self.append_token(Token.Variant.LEFT_BRACE),
        ')' => self.append_token(Token.Variant.RIGHT_BRACE),
        else => {
            self.append_error(c);
        },
    }

    self.offset += 1;
    self.column += 1;

    if (c == '\n') {
        self.line += 1;
        self.column = 0;
    }
}

pub fn scan(self: *Scanner) void {
    while (self.offset < self.input.len) {
        self.start_offset = self.offset;
        self.scan_token();
    }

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
