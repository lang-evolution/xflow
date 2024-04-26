const std = @import("std");
const Location = @import("./Location.zig");

invalid_char: u8,
location: Location,

const LexicalError = @This();
