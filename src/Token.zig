const Location = @import("./Location.zig");

pub const Variant = union(enum) {
    AT,
    CLAUSE_IMPLIES,
    COLON,
    COMMA,
    DOT,
    EOF, // End of file
    IDENTIFIER,
    LEFT_BRACE,
    RIGHT_BRACE,
};

variant: Variant,
lexeme: ?[]const u8, // only used for literals
location: Location,
