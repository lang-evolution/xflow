const std = @import("std");
const Token = @import("./Token.zig");
const Parser = @import("./Parser.zig");
const Location = @import("./Location.zig");
pub const LexicalError = @import("./LexicalError.zig");
const concat = std.mem.concat;
const allocPrint = std.fmt.allocPrint;
const Chameleon = @import("chameleon").Chameleon;

const Reporter = @This();

allocator: std.mem.Allocator,
xflow_file_src: []const u8,

pub fn init(allocator: std.mem.Allocator, xflow_file_src: []const u8) !*Reporter {
    const reporter = try allocator.create(Reporter);
    reporter.* = .{
        .allocator = allocator,
        .xflow_file_src = xflow_file_src,
    };
    return reporter;
}

pub fn reportAtLocation(self: *Reporter, message: []const u8, location: Location) !void {
    comptime var cham = Chameleon.init(.Auto);
    const location_error = try allocPrint(self.allocator, "<stdin_input>:{}:{}:", .{ location.line_start + 1, location.column_start + 1 });

    var lines = std.mem.splitSequence(u8, self.xflow_file_src, "\n");
    var line_index: usize = 0;
    var line_contents: []const u8 = "";
    var line_target: []u8 = undefined;

    while (lines.next()) |line| {
        if (line_index == location.line_start) {
            line_contents = line;

            line_target = try self.allocator.alloc(u8, line.len);
            for (0..line.len) |target_index| {
                if (target_index == location.column_start) {
                    line_target[target_index] = '^';
                } else if (location.column_start < target_index and target_index < location.column_end) {
                    line_target[target_index] = '~';
                } else {
                    line_target[target_index] = ' ';
                }
            }

            break;
        }
        line_index += 1;
    }

    std.debug.print(
        cham.bold().fmt("{s}") ++ cham.bold().red().fmt(" error: ") ++ cham.bold().fmt("{s}") ++ "\n{s}\n" ++ cham.green().fmt("{s}\n"),
        .{ location_error, message, line_contents, line_target },
    );
}

pub fn scannerLexicalErrors(self: *Reporter, errors: std.ArrayList(LexicalError)) !void {
    for (errors.items) |err| {
        try self.reportAtLocation(try allocPrint(self.allocator, "unexpected char: {c}", .{err.invalid_char}), err.location);
    }
}

pub fn parseFailures(self: *Reporter, failure_options: Parser.FailureOptions) !void {
    _ = self;
    _ = failure_options;
}

// pub fn reportOutput(alloc: std.mem.Allocator, comptime T: type, result: Parser.ParseResult(T), input: []const u8) ![]const u8 {
//     comptime var cham = Chameleon.init(.Auto);
//     return switch (result) {
//         .success_result => cham.bold().fmt("No Errors!"),
//         .failure_options => |failure_options| {
//             if (failure_options.found) |found| {
//                 const location_error = try allocPrint(alloc, "<stdin_input>:{}:{}:", .{ found.location.line_start + 1, found.location.column_start + 1 });
//                 var found_var = Token.stringify(found.variant);

//                 if (found_var.len == 1) {
//                     found_var = try concat(alloc, u8, &.{ "'", found_var, "'" });
//                 }

//                 var lines = std.mem.splitSequence(u8, input, "\n");
//                 var line_index: usize = 0;
//                 var line_contents: []const u8 = "";
//                 var line_target: []u8 = undefined;

//                 while (lines.next()) |line| {
//                     if (line_index == found.location.line_start) {
//                         line_contents = line;

//                         line_target = try alloc.alloc(u8, line.len);
//                         for (0..line.len) |target_index| {
//                             if (target_index == found.location.column_start) {
//                                 line_target[target_index] = '^';
//                             } else if (found.location.column_start < target_index and target_index < found.location.column_end) {
//                                 line_target[target_index] = '~';
//                             } else {
//                                 line_target[target_index] = ' ';
//                             }
//                         }

//                         break;
//                     }
//                     line_index += 1;
//                 }

//                 var expected_message: []const u8 = "";

//                 for (failure_options.expected.items, 0..) |expected_var, expected_var_index| {
//                     var stringified_var = Token.stringify(expected_var);

//                     if (stringified_var.len == 1) {
//                         stringified_var = try concat(alloc, u8, &.{ "'", stringified_var, "'" });
//                     }

//                     if (expected_var_index == 0) {
//                         expected_message = try concat(alloc, u8, &.{ expected_message, stringified_var });
//                     } else {
//                         expected_message = try concat(alloc, u8, &.{ expected_message, " or ", stringified_var });
//                     }
//                 }

//                 return try allocPrint(
//                     alloc,
//                     cham.bold().fmt("{s}") ++ cham.bold().red().fmt(" error: ") ++
//                         cham.bold().fmt("expected {s}, found {s}") ++ "\n{s}\n" ++ cham.green().fmt("{s}"),
//                     .{ location_error, expected_message, found_var, line_contents, line_target },
//                 );
//             } else {
//                 return "Strange Parser Error -- no EOF Returned";
//             }
//         },
//     };
// }
