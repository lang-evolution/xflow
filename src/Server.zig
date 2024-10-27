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

pub const Sessions = DoubleSlice(Session, max_connections);

const WebSocketHandler = WebSockets.Handler(Session);
pub const Session = struct {
    id: u64,
    settings: WebSocketHandler.WebSocketSettings,
};

var renderer: ?*Renderer = null;
var query_engine: ?*QueryEngine = null;
var sessions: ?Sessions = null;

fn renderSession(session: Session, handle: WebSockets.WsHandle) void {
    const render_result = renderer.?.render(session) catch |err| {
        std.log.warn("Render Error: {}", .{err});
        return;
    };

    WebSocketHandler.write(handle, &render_result, false) catch {};
}

fn renderSave(session: Session, message: []const u8) void {
    renderer.?.triggerSave(session.id, message) catch |err| {
        std.log.warn("Render Error: {}", .{err});
        return;
    };
}

fn onOpenWebSocket(session: ?*Session, handle: WebSockets.WsHandle) void {
    renderSession(session.?.*, handle);
}

fn onCloseWebSocket(session: ?*Session, uuid: isize) void {
    _ = uuid;
    _ = sessions.?.deleteValue(session.?.*);

    renderer.?.disconnect_session(session.?.*);
}

fn onWebSocketMessage(session: ?*Session, handle: WebSockets.WsHandle, message: []const u8, is_text: bool) void {
    if (is_text) {
        std.log.err("Got a text websocket message. This should never happen -- Ignoring", .{});
    } else {
        query_engine.?.addInputs(message) catch |err| {
            std.log.err("Failed to load additional inputs into the DB: {}", .{err});
        };
        
        renderSave(session.?.*, message);
        renderSession(session.?.*, handle);
    }
}

fn onUpgrade(request: zap.Request, target_protocol: []const u8) void {
    if (!std.mem.eql(u8, target_protocol, "websocket")) {
        request.setStatus(.bad_request);
        request.sendBody("invalid upgrade protocol, expected 'websocket'") catch unreachable;
    }

    const session = sessions.?.create() catch |err| {
        std.log.err("Too many connections: {}. Dropping the latest one", .{err});
        return;
    };
    session.*.id = std.crypto.random.int(u64);

    session.settings = .{
        .on_close = onCloseWebSocket,
        .on_open = onOpenWebSocket,
        .on_message = onWebSocketMessage,
    };
    session.settings.context = session;

    WebSocketHandler.upgrade(request.h, &session.settings) catch |err| {
        std.log.err("Upgrade failed: {}", .{err});
        return;
    };
}

fn handleRequest(request: zap.Request) void {
    request.setHeader("Content-Type", "application/wasm") catch return;
    request.sendFile("./zig-out/bin/xflow-front.wasm") catch return;
}

pub fn serve(alloc: std.mem.Allocator, inner_renderer: *Renderer, inner_query_engine: *QueryEngine) !void {
    renderer = inner_renderer;
    query_engine = inner_query_engine;

    sessions = try Sessions.alloc(alloc);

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
