const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const zap = @import("zap");

file: Syntax.XFlowFile,

const Server = @This();

const port = 8000;

var server: Server = undefined;

fn handleRequest(request: zap.Request) void {
    request.sendBody("hello") catch return;
}

fn begin() !void {
    var listener = zap.HttpListener.init(.{
        .port = port,
        .on_request = handleRequest,
        .max_clients = 100000,
    });
    try listener.listen();
    std.debug.print("Listening on 0.0.0.0:{}", .{port});

    zap.start(.{
        .workers = 4,
        .threads = 4,
    });
}

pub fn serve(file: Syntax.XFlowFile) void {
    server = Server{
        .file = file,
    };
    begin() catch |err| {
        std.debug.print("Server error: {}", .{err});
        std.os.exit(1);
    };
}
