const std = @import("std");

pub fn main() !void {
    // const allocator = std.heap.page_allocator;
    // const args = try std.process.argsAlloc(allocator);
    // defer std.process.argsFree(allocator, args);

    std.log.info("asdf", .{});
    std.debug.print("asdf\n", .{});
    // var general_purpose_allocator = std.heap.GeneralPurposeAllocator(.{}){};
    // const gpa = general_purpose_allocator.allocator();
    // const args = try std.process.argsAlloc(gpa);
    // defer std.process.argsFree(gpa, args);

    // for (args, 0..) |arg, i| {
    //     std.debug.print("{}: {s}\n", .{ i, arg });
    // }
}
