const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const zap = @import("zap");
const WebSockets = zap.WebSockets;

file: Syntax.XFlowFile,

const Server = @This();

const port = 8000;
const max_body_size = 100 * 1024 * 1024;
const max_connections = 1024 * 1024;

var server: Server = undefined;

const WebSocketHandler = WebSockets.Handler(Context);
var GlobalContextManager: ContextManager = undefined;

const Context = struct {
    index: usize,
    userName: []const u8,
    channel: []const u8,
    subscribeArgs: WebSocketHandler.SubscribeArgs,
    settings: WebSocketHandler.WebSocketSettings,
};

const ContextManager = struct {
    allocator: std.mem.Allocator,
    channel: []const u8,
    userNamePrefix: []const u8,
    lock: std.Thread.Mutex = .{},
    contexts: []?Context = undefined,

    const ContextManger = @This();

    pub fn init(allocator: std.mem.Allocator, channelName: []const u8, userNamePrefix: []const u8) ContextManager {
        const contexts = allocator.alloc(?Context, max_connections) catch unreachable;
        @memset(contexts, null);
        return .{
            .allocator = allocator,
            .channel = channelName,
            .userNamePrefix = userNamePrefix,
            .contexts = contexts,
        };
    }

    pub fn newContext(self: *ContextManager) !*Context {
        self.lock.lock();
        defer self.lock.unlock();

        const userName = try std.fmt.allocPrint(self.allocator, "{s}{}", .{ self.userNamePrefix, self.contexts.len });
        const context: Context = .{
            .index = undefined,
            .userName = userName,
            .channel = self.channel,
            .subscribeArgs = .{
                .channel = self.channel,
                .force_text = true,
                .context = null,
            },
            .settings = .{
                .on_open = onOpenWebSocket,
                .on_close = onCloseWebSocket,
                .on_message = onWebSocketMessage,
                .context = null,
            },
        };

        for (self.contexts, 0..) |inner_context, context_index| {
            if (inner_context) |_| {} else {
                self.contexts[context_index] = context;
                const context_pointer = &self.contexts[context_index].?;

                context_pointer.subscribeArgs.context = context_pointer;
                context_pointer.settings.context = context_pointer;
                context_pointer.index = context_index;

                return context_pointer;
            }
        }

        return error.TooManyConnections;
    }

    pub fn removeContext(self: *ContextManager, context: ?*Context) void {
        if (context) |inner_context| {
            self.contexts[inner_context.index] = null;
        }
    }
};

fn onOpenWebSocket(context: ?*Context, handle: WebSockets.WsHandle) void {
    _ = context;

    WebSocketHandler.write(handle, "welcome", true) catch {};
    
}

fn onCloseWebSocket(context: ?*Context, uuid: isize) void {
    _ = uuid;
    GlobalContextManager.removeContext(context);
}

fn onWebSocketMessage(context: ?*Context, handle: WebSockets.WsHandle, message: []const u8, is_text: bool) void {
    _ = context;
    _ = handle;
    _ = is_text;

    std.log.info("got message {s}", .{message});

    // TODO
}

fn onUpgrade(request: zap.Request, target_protocol: []const u8) void {
    if (!std.mem.eql(u8, target_protocol, "websocket")) {
        request.setStatus(.bad_request);
        request.sendBody("invalid upgrade protocol, expected 'websocket'") catch unreachable;
    }

    var context = GlobalContextManager.newContext() catch {
        std.log.err("Reached too many connections, dropping connection", .{});
        return;
    };

    WebSocketHandler.upgrade(request.h, &context.settings) catch |err| {
        std.log.err("Upgrade failed: {}", .{err});
        return;
    };
}

fn handleRequest(request: zap.Request) void {
    request.setHeader("Content-Type", "text/html") catch return;
    request.sendBody("<b>hello</b>") catch return;
}

fn begin(allocator: std.mem.Allocator) !void {
    GlobalContextManager = ContextManager.init(allocator, "chatroom", "user-");

    var listener = zap.HttpListener.init(.{
        .port = port,
        .on_request = handleRequest,
        .on_upgrade = onUpgrade,
        .max_clients = max_connections,
        .max_body_size = max_body_size,
        .public_folder = "./static",
    });
    try listener.listen();
    std.log.info("Listening on 0.0.0.0:{}", .{port});

    zap.start(.{
        .workers = 1,
        .threads = 1,
    });
}

pub fn serve(allocator: std.mem.Allocator, file: Syntax.XFlowFile) void {
    server = Server{
        .file = file,
    };
    begin(allocator) catch |err| {
        std.debug.print("Server error: {}", .{err});
        std.os.exit(1);
    };
}
