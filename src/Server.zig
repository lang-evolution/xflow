const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const zap = @import("zap");
const WebSockets = zap.WebSockets;
const Preprocessor = @import("./Preprocessor.zig");
const Renderer = @import("./Renderer.zig");
const QueryEngine = @import("./QueryEngine.zig");
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

file: Syntax.XFlowFile,

const Server = @This();

const port = 8000;
const max_body_size = 100 * 1024 * 1024;
const max_connections = 128;

pub const Session = usize;

const WebSocketHandler = WebSockets.Handler(Session);

var renderer: ?*Renderer = undefined;
var query_engine: ?*QueryEngine = undefined;

fn renderSession(session: Session, handle: WebSockets.WsHandle) void {
    const render_result = renderer.?.render(session) catch |err| {
        std.log.warn("Render Error: {}", .{err});
        return;
    };
    WebSocketHandler.write(handle, render_result, false) catch {};
}

fn onOpenWebSocket(session: ?*Session, handle: WebSockets.WsHandle) void {
    renderSession(session.?.*, handle);
}

// fn onCloseWebSocket(connection_index: ?*ConnectionIndex, uuid: isize) void {}

fn onWebSocketMessage(session: ?*Session, handle: WebSockets.WsHandle, message: []const u8, is_text: bool) void {
    _ = is_text;
    query_engine.?.addInputs(message) catch |err| {
        std.log.err("Failed to load additional inputs into the DB: {}", .{err});
    };
    renderSession(session.?.*, handle);
}

fn onUpgrade(request: zap.Request, target_protocol: []const u8) void {
    if (!std.mem.eql(u8, target_protocol, "websocket")) {
        request.setStatus(.bad_request);
        request.sendBody("invalid upgrade protocol, expected 'websocket'") catch unreachable;
    }

    var session = std.crypto.random.int(Session);

    var settings = .{
        // .on_close = onCloseWebSocket,
        .on_open = onOpenWebSocket,
        .on_message = onWebSocketMessage,
        .context = &session,
    };

    WebSocketHandler.upgrade(request.h, &settings) catch |err| {
        std.log.err("Upgrade failed: {}", .{err});
        return;
    };
}

fn handleRequest(request: zap.Request) void {
    request.setHeader("Content-Type", "application/wasm") catch return;
    request.sendFile("./zig-out/bin/xflow-front.wasm") catch return;
}

pub fn serve(inner_renderer: *Renderer, inner_query_engine: *QueryEngine) !void {

    renderer = inner_renderer;
    query_engine = inner_query_engine;

    var listener = zap.HttpListener.init(.{
        .port = port,
        .on_request = handleRequest,
        .on_upgrade = onUpgrade,
        .max_clients = max_connections,
        .max_body_size = max_body_size,
        .public_folder = "./static",
    });
    listener.listen() catch |err| {
        std.debug.print("Server error: {}", .{err});
        // std.posix.exit(1);
    };
    std.log.info("Listening on 0.0.0.0:{}", .{port});

    zap.start(.{
        .workers = 1,
        .threads = 1,
    });
}
