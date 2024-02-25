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
    LESS_THAN,
    GREATER_THAN,
    FORWARD_SLASH,
    DOUBLE_QUOTE,
    SINGLE_QUOTE,
    TEMPLATE_DELIMITER,
    EQUALS,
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
        .LESS_THAN => "<",
        .GREATER_THAN => ">",
        .FORWARD_SLASH => "/",
        .DOUBLE_QUOTE => "\"",
        .SINGLE_QUOTE => "'",
        .TEMPLATE_DELIMITER => "```",
        .EQUALS => "=",
    };
}

pub fn has_lexeme(variant: Variant) bool {
    return variant == Variant.IDENTIFIER;
}

variant: Variant,
lexeme: ?[]const u8 = null, // only used for literals
location: Location = Location.zero,
