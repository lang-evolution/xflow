const std = @import("std");
const Token = @import("./Token.zig");
const Parser = @import("./Parser.zig");
const concat = std.mem.concat;
const allocPrint = std.fmt.allocPrint;
const Chameleon = @import("chameleon").Chameleon;

pub fn reportOutput(alloc: std.mem.Allocator, comptime T: type, result: Parser.ParseResult(T), input: []const u8) ![]const u8 {
    comptime var cham = Chameleon.init(.Auto);
    return switch (result) {
        .success_result => cham.green().bold().underline().fmt("No Errors!"),
        .failure_options => |failure_options| {
            var location_error: []const u8 = "Reached end of File";
            // var code_display: []const u8 = "";
            var found_var: []const u8 = "end of file";

            if (failure_options.found) |found| {
                location_error = try allocPrint(alloc, "<stdin_input>:{}:{}:", .{ found.location.line_start + 1, found.location.column_start + 1 });
                found_var = Token.stringify(found.variant);

                if (found_var.len == 1) {
                    found_var = try concat(alloc, u8, &.{ "'", found_var, "'" });
                }

                _ = input;
                // var lines = std.mem.splitSequence(u8, input, "\n");
                // var line_index: usize = 0;
                // var line_contents: []const u8 = "";

                // while(lines.next()) |line| {
                //     if (line_index == failure_options.found.?.location.line_start) {
                //         line_contents = line;
                //         line_index += 1;
                //     }
                // }
                //
            }

            var expected_message: []const u8 = "";

            for (failure_options.expected.items, 0..) |expected_var, expected_var_index| {
                var stringified_var = Token.stringify(expected_var);

                if (stringified_var.len == 1) {
                    stringified_var = try concat(alloc, u8, &.{ "'", stringified_var, "'" });
                }

                if (expected_var_index == 0) {
                    expected_message = try concat(alloc, u8, &.{ expected_message, stringified_var });
                } else {
                    expected_message = try concat(alloc, u8, &.{ expected_message, " or ", stringified_var });
                }
            }

            return try allocPrint(
                alloc,
                cham.bold().fmt("{s}") ++ cham.bold().red().fmt(" error: ") ++ cham.bold().fmt("expected {s}, found {s}"),
                .{ location_error, expected_message, found_var },
            );
        },
    };
}
