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
        const contexts = allocator.alloc(?Context, max_connections);
        @memset(contexts, null);
        return .{
            .allocator = allocator,
            .channel = channelName,
            .userNamePrefix = userNamePrefix,
            .contexts = contexts,
        };
    }

    pub fn deinit(self: *ContextManager) void {
        for (self.contexts.items) |context| {
            self.allocator.free(context);
        }
        self.contexts.deinit();
    }

    pub fn newContext(self: *ContextManager) !*Context {
        self.lock.lock();
        defer self.lock.unlock();

        const context = try self.allocator.create(Context);
        const userName = try std.fmt.allocPrint(self.allocator, "{s}{}", .{self.userNamePrefix, self.contexts.items.len});
        context.* = .{
            .userName = userName,
            .channel = self.channel,
            .subscribeArgs = .{
                .channel = self.channel,
                .force_text = true,
                .context = context,
            },
            .settings = .{
                .on_open = onOpenWebSocket,
                .on_close = onCloseWebSocket,
                .on_message = onWebSocketMessage,
                .context = context,
            },
        };
    }
};

fn handleRequest(request: zap.Request) void {
    request.setHeader("Content-Type", "text/html") catch return;
    request.sendBody("<b>hello</b>") catch return;
}

fn begin(allocator: std.mem.Allocator) !void {

    GlobalContextManager = ContextManager.init(allocator, "chatroom", "user-");
    
    var listener = zap.HttpListener.init(.{
        .port = port,
        .on_request = handleRequest,
        .max_clients = 100000,
        .max_body_size = max_body_size,
        .public_folder = "./static",
    });
    try listener.listen();
    std.debug.print("Listening on 0.0.0.0:{}", .{port});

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
