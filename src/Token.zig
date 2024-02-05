const Location = @import("./Location.zig");

pub const Variant = union(enum) {
    AT,
    CLAUSE_IMPLIES,
    COLON,
    DOT,
    EOF, // End of file
    RELATION_NAME,
    LEFT_BRACE,
    RIGHT_BRACE,
};

variant: Variant,
lexeme: ?[]const u8, // only used for literals
location: Location,
