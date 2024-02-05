const std = @import("std");
const Location = @import("./Location.zig");

invalid_char: u8,
location: Location,

const LexicalError = @This();

// prints errors that display the line of code along with the location and error message
pub fn helpful_within_code(self: LexicalError, code: []const u8) []const u8 {

    // TODO make error handling that displays the source and position (like Rust's)

    _ = self;
    _ = code;
    return "" ++ "";
}

pub fn print_helpful_within_code(self: LexicalError, code: []const u8) void {
    std.debug.print(self.helpful_within_code(code), .{});
}
