const Location = @import("./Location.zig");

pub const Variant = enum {
    AT,
    CLAUSE_IMPLIES,
    COLON,
    COMMA,
    DOT,
    EOF, // End of file
    IDENTIFIER,
    SEMICOLON,
    MINUS,
    LEFT_BRACE,
    RIGHT_BRACE,
    LEFT_CURLY_BRACE,
    RIGHT_CURLY_BRACE,
    LEFT_BRACKET,
    RIGHT_BRACKET,
    LESS_THAN,
    GREATER_THAN,
    LESS_THAN_OR_EQ,
    GREATER_THAN_OR_EQ,
    FORWARD_SLASH,
    QUOTED_TEXT,
    TEMPLATE_DELIMITER,
    EQUALS,
    DOUBLE_EQUALS,
    NOT_EQUALS,
    NOT,
    DOLLAR,
    PLUS,
    STAR,
    PERCENT,
    HASH,

    TEMPLATE_REF, // in the format: .Post

    ID_INSTANCE, // in the format &something_id

    // Start with a DOT
    DOT_KEYWORD_BIND,
    DOT_KEYWORD_DELETE,
    DOT_KEYWORD_FOR,
    DOT_KEYWORD_INIT,
    DOT_KEYWORD_SAVE,

    // Don't start with a dot
    KEYWORD_AS,
    KEYWORD_IN,
    KEYWORD_AND,
    KEYWORD_FROM,
    KEYWORD_SORT,
    KEYWORD_PAGE,
    KEYWORD_IMPORT,
    KEYWORD_FN,
    KEYWORD_RETURN,
    KEYWORD_IF,
    KEYWORD_ELSE,
    KEYWORD_VAR,
    KEYWORD_MIGRATE,
    KEYWORD_FN_TEST,
    KEYWORD_QUERY_TEST,
    KEYWORD_INPUTS,
    KEYWORD_EXPECTED_OUTPUTS,
    KEYWORD_NAMESPACE,
    KEYWORD_REDUCE,

    KEYWORD_TRUE,
    KEYWORD_FALSE,

    INTEGER,
    FLOAT,
};

pub fn stringify(variant: Variant) []const u8 {
    return switch (variant) {
        .AT => "@",
        .CLAUSE_IMPLIES => ":-",
        .COLON => ":",
        .COMMA => ",",
        .DOT => ".",
        .EOF => "end of file",
        .IDENTIFIER => "identifier",
        .MINUS => "-",
        .SEMICOLON => ";",
        .LEFT_BRACE => "(",
        .RIGHT_BRACE => ")",
        .LEFT_CURLY_BRACE => "{",
        .RIGHT_CURLY_BRACE => "}",
        .LEFT_BRACKET => "[",
        .RIGHT_BRACKET => "]",
        .LESS_THAN => "<",
        .LESS_THAN_OR_EQ => "<=",
        .GREATER_THAN => ">",
        .GREATER_THAN_OR_EQ => ">=",
        .FORWARD_SLASH => "/",
        .QUOTED_TEXT => "quoted text",
        .TEMPLATE_DELIMITER => "```",
        .EQUALS => "=",
        .DOUBLE_EQUALS => "==",
        .NOT_EQUALS => "!=",
        .NOT => "!",
        .DOLLAR => "$",
        .PLUS => "+",
        .STAR => "*",
        .PERCENT => "%",
        .HASH => "#",

        .TEMPLATE_REF => "template reference",

        .ID_INSTANCE => "id instance",

        .DOT_KEYWORD_BIND => "keyword .bind",
        .DOT_KEYWORD_DELETE => "keyword .delete",
        .DOT_KEYWORD_FOR => "keyword .for",
        .DOT_KEYWORD_INIT => "keyword .init",
        .DOT_KEYWORD_SAVE => "keyword .save",

        .KEYWORD_AS => "keyword as",
        .KEYWORD_IN => "keyword in",
        .KEYWORD_AND => "keyword and",
        .KEYWORD_FROM => "keyword from",
        .KEYWORD_SORT => "keyword sort",
        .KEYWORD_PAGE => "keyword page",
        .KEYWORD_IMPORT => "keyword import",
        .KEYWORD_FN => "keyword fn",
        .KEYWORD_RETURN => "keyword return",
        .KEYWORD_IF => "keyword if",
        .KEYWORD_ELSE => "keyword else",
        .KEYWORD_VAR => "keyword var",
        .KEYWORD_MIGRATE => "keyword migrate",
        .KEYWORD_FN_TEST => "keyword fn_test",
        .KEYWORD_QUERY_TEST => "keyword query_test",
        .KEYWORD_INPUTS => "keyword inputs",
        .KEYWORD_EXPECTED_OUTPUTS => "keyword expected_outputs",
        .KEYWORD_NAMESPACE => "keyword namespace",
        .KEYWORD_REDUCE => "keyword reduce",

        .KEYWORD_TRUE => "keyword true",
        .KEYWORD_FALSE => "keyword false",

        .INTEGER => "int",
        .FLOAT => "float",
    };
}

pub fn has_lexeme(variant: Variant) bool {
    return switch (variant) {
        .IDENTIFIER, .TEMPLATE_REF, .QUOTED_TEXT => true,
        else => false,
    };
}

variant: Variant,
lexeme: ?[]const u8 = null, // only used for literals
location: Location = Location.zero,
