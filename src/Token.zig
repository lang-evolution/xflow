const Location = @import("./Location.zig");

pub const Variant = enum {
    AT,
    CLAUSE_IMPLIES,
    COLON,
    COMMA,
    DOT,
    EOF, // End of file
    IDENTIFIER,
    LEFT_BRACE,
    RIGHT_BRACE,
    LEFT_BRACKET,
    RIGHT_BRACKET,
    LESS_THAN,
    GREATER_THAN,
    FORWARD_SLASH,
    QUOTED_TEXT,
    TEMPLATE_DELIMITER,
    EQUALS,

    TEMPLATE_REF, // in the format: .Post

    // they all start with a DOT
    KEYWORD_BIND,
    KEYWORD_DELETE,
    KEYWORD_FOR,
    KEYWORD_INIT,
    KEYWORD_SAVE,
};

fn stringify(variant: Variant) []const u8 {
    return switch (variant) {
        .AT => "@",
        .CLAUSE_IMPLIES => ":-",
        .COLON => ":",
        .COMMA => ",",
        .DOT => ".",
        .EOF => "end of file",
        .IDENTIFIER => "identifier",
        .LEFT_BRACE => "(",
        .RIGHT_BRACE => ")",
        .LEFT_BRACKET => "[",
        .RIGHT_BRACKET => "]",
        .LESS_THAN => "<",
        .GREATER_THAN => ">",
        .FORWARD_SLASH => "/",
        .QUOTED_TEXT => "quoted text",
        .TEMPLATE_DELIMITER => "```",
        .EQUALS => "=",

        .TEMPLATE_REF => "template reference",

        .KEYWORD_BIND => "keyword .bind",
        .KEYWORD_DELETE => "keyword .delete",
        .KEYWORD_FOR => "keyword .for",
        .KEYWORD_INIT => "keyword .init",
        .KEYWORD_SAVE => "keyword .save",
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
