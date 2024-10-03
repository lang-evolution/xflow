const std = @import("std");
const testing = std.testing;
const Token = @import("./Token.zig");
const LexicalError = @import("./LexicalError.zig");
const Location = @import("./Location.zig");
const pretty = @import("pretty");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Namespace = Preprocessor.Namespace;

const Scanner = @This();

const V = Token.Variant;

alloc: std.mem.Allocator,
input: []const u8,
tokens: std.ArrayList(Token),
lexical_errors: std.ArrayList(LexicalError),
offset: u64 = 0,
line: u64 = 0,
column: u64 = 0,

offset_start: u64 = 0,
column_start: u64 = 0,

pub fn scan(alloc: std.mem.Allocator, input: []const u8, reporter: ?*Reporter, namespace: Namespace) !Scanner {
    var scanner = Scanner{
        .alloc = alloc,
        .input = input,
        .tokens = std.ArrayList(Token).init(alloc),
        .lexical_errors = std.ArrayList(LexicalError).init(alloc),
        .offset = 0,
        .line = 0,
        .column = 0,
    };

    scanner.scanInner();

    if (scanner.lexical_errors.items.len > 0) {
        if (reporter) |inner_reporter| {
            try inner_reporter.scannerLexicalErrors(namespace, scanner.lexical_errors);
        }
        return error.ScannerInvalidChar;
    }

    return scanner;
}

fn currentLocation(self: *Scanner) Location {
    return .{
        .offset_start = self.offset_start,
        .offset_end = self.offset + 1,
        .line_start = self.line,
        .line_end = self.line,
        .column_start = self.column_start,
        .column_end = self.column + 1,
    };
}

fn appendToken(self: *Scanner, variant: V) void {
    _ = self.tokens.append(.{
        .variant = variant,
        .lexeme = null,
        .location = self.currentLocation(),
    }) catch null;
}

fn appendError(self: *Scanner, invalid_char: u8) void {
    _ = self.lexical_errors.append(.{
        .invalid_char = invalid_char,
        .location = self.currentLocation(),
    }) catch null;
}

fn reachedEnd(self: *Scanner) bool {
    return self.offset >= self.input.len;
}

fn reachedPeekEnd(self: *Scanner) bool {
    return self.offset + 1 >= self.input.len;
}

fn advanceToNextChar(self: *Scanner) void {
    const was_newline = !self.reachedEnd() and self.input[self.offset] == '\n';

    self.offset += 1;
    self.column += 1;

    if (was_newline) {
        self.line += 1;
        self.column = 0;
    }
}

fn matchNext(self: *Scanner, char: u8) bool {
    if (self.reachedPeekEnd()) {
        return false;
    } else if (self.input[self.offset + 1] == char) {
        self.advanceToNextChar();
        return true;
    } else {
        return false;
    }
}

pub fn validIdentifierFirstChar(c: u8) bool {
    return switch (c) {
        '_', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

pub fn validIdentifierTailChar(c: u8) bool {
    return switch (c) {
        '_', '0'...'9', 'A'...'Z', 'a'...'z' => true,
        else => false,
    };
}

pub fn validNumberChar(c: u8) bool {
    return switch (c) {
        '0'...'9', '.' => true,
        else => false,
    };
}

pub fn validNumberStartingChar(c: u8) bool {
    return switch (c) {
        '0'...'9' => true,
        else => false,
    };
}

fn identifier(self: *Scanner) void {
    while (!self.reachedPeekEnd() and validIdentifierTailChar(self.input[self.offset + 1])) {
        self.advanceToNextChar();
    }

    _ = self.tokens.append(.{
        .variant = V.IDENTIFIER,
        .lexeme = self.input[self.offset_start .. self.offset + 1],
        .location = self.currentLocation(),
    }) catch null;
}

fn number(self: *Scanner) void {
    while (!self.reachedPeekEnd() and validNumberChar(self.input[self.offset + 1])) {
        self.advanceToNextChar();
    }

    const lexeme = self.input[self.offset_start .. self.offset + 1];

    var variant = V.INTEGER;

    if (std.mem.containsAtLeast(u8, lexeme, 1, ".")) {
        variant = V.FLOAT;
    }

    _ = self.tokens.append(.{
        .variant = variant,
        .lexeme = lexeme,
        .location = self.currentLocation(),
    }) catch null;
}

fn matchKeyword(self: *Scanner, keyword: []const u8, dot: bool) bool {
    const start_offset = self.offset;
    const start_line = self.line;
    const start_column = self.column;

    var count: usize = 0;

    if (dot) {
        while (!self.reachedPeekEnd() and self.input[self.offset + 1] == keyword[count]) {
            self.advanceToNextChar();
            count += 1;

            if (count == keyword.len) {
                return true;
            }
        }
    } else {
        while (!self.reachedEnd() and self.input[self.offset] == keyword[count]) {
            if (count == keyword.len - 1) {
                if (!self.reachedPeekEnd() and validIdentifierTailChar(self.input[self.offset + 1])) {
                    break;
                } else {
                    return true;
                }
            }

            self.advanceToNextChar();
            count += 1;
        }
    }

    self.offset = start_offset;
    self.line = start_line;
    self.column = start_column;

    return false;
}

fn quotedText(self: *Scanner, quote_char: u8) void {
    while (!self.reachedPeekEnd() and self.input[self.offset + 1] != quote_char) {
        self.advanceToNextChar();
    }

    if (!self.reachedPeekEnd()) {
        self.advanceToNextChar();
    }

    _ = self.tokens.append(.{
        .variant = V.QUOTED_TEXT,
        .lexeme = self.input[self.offset_start + 1 .. self.offset],
        .location = self.currentLocation(),
    }) catch null;
}

fn idInstanceText(self: *Scanner) void {
    while (!self.reachedPeekEnd() and validIdentifierTailChar(self.input[self.offset + 1])) {
        self.advanceToNextChar();
    }

    _ = self.tokens.append(.{
        .variant = V.ID_INSTANCE,
        .lexeme = self.input[self.offset_start + 1 .. self.offset + 1],
        .location = self.currentLocation(),
    }) catch null;
}

fn templateRef(self: *Scanner) bool {
    if (self.reachedPeekEnd()) {
        return false;
    }

    // We are in the middle of a something.Caps() value
    if (self.offset > 0 and validIdentifierTailChar(self.input[self.offset - 1])) {
        return false;
    }

    switch (self.input[self.offset + 1]) {
        'A'...'Z' => {},
        else => {
            return false;
        },
    }

    self.advanceToNextChar();

    while (!self.reachedPeekEnd() and validIdentifierTailChar(self.input[self.offset + 1])) {
        self.advanceToNextChar();
    }

    _ = self.tokens.append(.{
        .variant = V.TEMPLATE_REF,
        .lexeme = self.input[self.offset_start + 1 .. self.offset + 1],
        .location = self.currentLocation(),
    }) catch null;

    return true;
}

fn skipLine(self: *Scanner) void {
    while (!self.reachedPeekEnd() and self.input[self.offset + 1] != '\n') {
        self.advanceToNextChar();
    }
}

fn scanToken(self: *Scanner) void {
    const c = self.input[self.offset];

    switch (c) {
        '@' => self.appendToken(V.AT),
        ':' => {
            if (self.matchNext('-')) {
                self.appendToken(V.CLAUSE_IMPLIES);
            } else {
                self.appendToken(V.COLON);
            }
        },
        '.' => {
            if (self.matchKeyword("bind", true)) {
                self.appendToken(V.DOT_KEYWORD_BIND);
            } else if (self.matchKeyword("delete", true)) {
                self.appendToken(V.DOT_KEYWORD_DELETE);
            } else if (self.matchKeyword("for", true)) {
                self.appendToken(V.DOT_KEYWORD_FOR);
            } else if (self.matchKeyword("init", true)) {
                self.appendToken(V.DOT_KEYWORD_INIT);
            } else if (self.matchKeyword("save", true)) {
                self.appendToken(V.DOT_KEYWORD_SAVE);
            } else {
            // } else if (!self.templateRef()) {
                self.appendToken(V.DOT);
            }
        },
        '-' => self.appendToken(V.MINUS),
        ';' => self.appendToken(V.SEMICOLON),
        '(' => self.appendToken(V.LEFT_BRACE),
        ')' => self.appendToken(V.RIGHT_BRACE),
        '{' => self.appendToken(V.LEFT_CURLY_BRACE),
        '}' => self.appendToken(V.RIGHT_CURLY_BRACE),
        '[' => self.appendToken(V.LEFT_BRACKET),
        ']' => self.appendToken(V.RIGHT_BRACKET),
        ',' => self.appendToken(V.COMMA),
        '<' => {
            if (self.matchNext('=')) {
                self.appendToken(V.LESS_THAN_OR_EQ);
            } else {
                self.appendToken(V.LESS_THAN);
            }
        },
        '>' => {
            if (self.matchNext('=')) {
                self.appendToken(V.GREATER_THAN_OR_EQ);
            } else {
                self.appendToken(V.GREATER_THAN);
            }
        },
        '/' => {
            if (self.matchNext('/')) {
                self.skipLine();
            } else {
                self.appendToken(V.FORWARD_SLASH);
            }
        },
        '"' => self.quotedText('"'),
        '\'' => self.quotedText('\''),
        '&' => self.idInstanceText(),
        '`' => {
            if (self.matchNext('`') and self.matchNext('`')) {
                self.appendToken(V.TEMPLATE_DELIMITER);
            } else {
                self.appendError(c);
            }
        },
        '=' => {
            if (self.matchNext('=')) {
                self.appendToken(V.DOUBLE_EQUALS);
            } else {
                self.appendToken(V.EQUALS);
            }
        },
        '!' => {
            if (self.matchNext('=')) {
                self.appendToken(V.NOT_EQUALS);
            } else {
                self.appendToken(V.NOT);
            }
        },
        '$' => self.appendToken(V.DOLLAR),
        '+' => self.appendToken(V.PLUS),
        '*' => self.appendToken(V.STAR),
        '%' => self.appendToken(V.PERCENT),
        '#' => self.appendToken(V.HASH),
        ' ', '\r', '\t', '\n' => {},
        else => {
            if (self.matchKeyword("as", false)) {
                self.appendToken(V.KEYWORD_AS);
            } else if (self.matchKeyword("in", false)) {
                self.appendToken(V.KEYWORD_IN);
            } else if (self.matchKeyword("and", false)) {
                self.appendToken(V.KEYWORD_AND);
            } else if (self.matchKeyword("from", false)) {
                self.appendToken(V.KEYWORD_FROM);
            } else if (self.matchKeyword("true", false)) {
                self.appendToken(V.KEYWORD_TRUE);
            } else if (self.matchKeyword("false", false)) {
                self.appendToken(V.KEYWORD_FALSE);
            } else if (self.matchKeyword("sort", false)) {
                self.appendToken(V.KEYWORD_SORT);
            } else if (self.matchKeyword("page", false)) {
                self.appendToken(V.KEYWORD_PAGE);
            } else if (self.matchKeyword("import", false)) {
                self.appendToken(V.KEYWORD_IMPORT);
            } else if (self.matchKeyword("fn", false)) {
                self.appendToken(V.KEYWORD_FN);
            } else if (self.matchKeyword("return", false)) {
                self.appendToken(V.KEYWORD_RETURN);
            } else if (self.matchKeyword("if", false)) {
                self.appendToken(V.KEYWORD_IF);
            } else if (self.matchKeyword("else", false)) {
                self.appendToken(V.KEYWORD_ELSE);
            } else if (self.matchKeyword("var", false)) {
                self.appendToken(V.KEYWORD_VAR);
            } else if (self.matchKeyword("migrate", false)) {
                self.appendToken(V.KEYWORD_MIGRATE);
            } else if (self.matchKeyword("fn_test", false)) {
                self.appendToken(V.KEYWORD_FN_TEST);
            } else if (self.matchKeyword("query_test", false)) {
                self.appendToken(V.KEYWORD_QUERY_TEST);
            } else if (self.matchKeyword("inputs", false)) {
                self.appendToken(V.KEYWORD_INPUTS);
            } else if (self.matchKeyword("expected_outputs", false)) {
                self.appendToken(V.KEYWORD_EXPECTED_OUTPUTS);
            } else if (self.matchKeyword("namespace", false)) {
                self.appendToken(V.KEYWORD_NAMESPACE);
            } else if (self.matchKeyword("reduce", false)) {
                self.appendToken(V.KEYWORD_REDUCE);
            } else if (validNumberStartingChar(c)) {
                self.number();
            } else if (validIdentifierFirstChar(c)) {
                self.identifier();
            } else {
                self.appendError(c);
            }
        },
    }

    self.advanceToNextChar();
}

fn scanInner(self: *Scanner) void {
    while (!self.reachedEnd()) {
        self.offset_start = self.offset;
        self.column_start = self.column;

        self.scanToken();
    }

    self.offset_start = self.offset;
    self.column_start = self.column;

    self.appendToken(V.EOF);
}

test "Correct Single Char Tokens" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.AT,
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
        .variant = V.EOF,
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

    const src = "@";
    const reporter = try Reporter.init(alloc);
    try testing.expectEqualDeep(expected, (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens);
}

test "Invalid Char" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const src = "~";
    // const reporter = try Reporter.init(alloc, src);
    try testing.expectEqual(error.ScannerInvalidChar, Scanner.scan(alloc, src, null, Namespace.srcOnly(src)));
}

test "Token with length two" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.CLAUSE_IMPLIES,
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
        .variant = V.EOF,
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

    const src = ":-";
    const reporter = try Reporter.init(alloc);
    try testing.expectEqualDeep(expected, (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens);
}

test "Identifier" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.IDENTIFIER,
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
        .variant = V.EOF,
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

    const src = "Valid22";
    const reporter = try Reporter.init(alloc);
    try testing.expectEqualDeep(expected, (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens);
}

test "Identifier of only a single char" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.IDENTIFIER,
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
        .variant = V.EOF,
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

    const src = "V";
    const reporter = try Reporter.init(alloc);
    try testing.expectEqualDeep(expected, (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens);
}

test "Template delimiter" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.TEMPLATE_DELIMITER,
        .lexeme = null,
        .location = .{
            .offset_start = 0,
            .offset_end = 3,
            .line_start = 0,
            .line_end = 0,
            .column_start = 0,
            .column_end = 3,
        },
    });
    try expected.append(.{
        .variant = V.EOF,
        .lexeme = null,
        .location = .{
            .offset_start = 3,
            .offset_end = 4,
            .line_start = 0,
            .line_end = 0,
            .column_start = 3,
            .column_end = 4,
        },
    });

    const src = "```";
    const reporter = try Reporter.init(alloc);
    try testing.expectEqualDeep(expected, (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens);
}

test "Dot Keywords" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.DOT_KEYWORD_DELETE,
        .lexeme = null,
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
        .variant = V.EOF,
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

    const src = ".delete";
    const reporter = try Reporter.init(alloc);
    const actual = (try Scanner.scan(alloc, ".delete", reporter, Namespace.srcOnly(src))).tokens;

    // try pretty.print(alloc, actual, .{});
    try testing.expectEqualDeep(expected, actual);
}

// test "Template Ref" {
//     var arena = std.heap.ArenaAllocator.init(testing.allocator);
//     const alloc = arena.allocator();
//     defer arena.deinit();

//     var expected = std.ArrayList(Token).init(alloc);
//     try expected.append(.{
//         .variant = V.TEMPLATE_REF,
//         .lexeme = "Post",
//         .location = .{
//             .offset_start = 0,
//             .offset_end = 5,
//             .line_start = 0,
//             .line_end = 0,
//             .column_start = 0,
//             .column_end = 5,
//         },
//     });
//     try expected.append(.{
//         .variant = V.EOF,
//         .lexeme = null,
//         .location = .{
//             .offset_start = 5,
//             .offset_end = 6,
//             .line_start = 0,
//             .line_end = 0,
//             .column_start = 5,
//             .column_end = 6,
//         },
//     });

//     const src = ".Post";
//     const reporter = try Reporter.init(alloc);
//     const actual = (try Scanner.scan(alloc, ".Post", reporter, Namespace.srcOnly(src))).tokens;

//     // try pretty.print(alloc, actual, .{});
//     try testing.expectEqualDeep(expected, actual);
// }

test "Keyword" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    var expected = std.ArrayList(Token).init(alloc);
    try expected.append(.{
        .variant = V.KEYWORD_AS,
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
        .variant = V.EOF,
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

    const src = "as";
    const reporter = try Reporter.init(alloc);
    const actual = (try Scanner.scan(alloc, src, reporter, Namespace.srcOnly(src))).tokens;

    // try pretty.print(alloc, actual, .{});
    try testing.expectEqualDeep(expected, actual);
}
