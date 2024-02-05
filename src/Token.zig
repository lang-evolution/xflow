// TODO make error handling that displays the source and position (like Rust's)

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

offset_start: u64,
offset_end: u64,

line_start: u64,
line_end: u64,

column_start: u64,
column_end: u64,
