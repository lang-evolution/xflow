const std = @import("std");
const testing = std.testing;
const Syntax = @import("./Syntax.zig");
const Renderer = @import("./Renderer.zig");
const zap = @import("zap");
const WebSockets = zap.WebSockets;
const RenderContext = @import("./RenderContext.zig");
const Derive = @import("./Derive.zig");
const Reporter = @import("./Reporter.zig");
const Preprocessor = @import("./Preprocessor.zig");

file: Syntax.XFlowFile,

const Server = @This();

const port = 8000;
const max_body_size = 100 * 1024 * 1024;
const max_connections = 128;

var server: Server = undefined;

const WebSocketHandler = WebSockets.Handler(Context);
var GlobalContextManager: ContextManager = undefined;

pub const Context = struct {
    used: bool = false,
    subscribeArgs: WebSocketHandler.SubscribeArgs = undefined,
    settings: WebSocketHandler.WebSocketSettings = undefined,
    render_context: RenderContext,
};

const ContextManager = struct {
    allocator: std.mem.Allocator,
    lock: std.Thread.Mutex = .{},
    contexts: []Context,
    renderer: Renderer,
    derive: *Derive,

    const ContextManger = @This();

    pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile, preprocessor: *Preprocessor) !ContextManager {
        const contexts = try allocator.alloc(Context, max_connections);
        const derive = try allocator.create(Derive);
        derive.* = try Derive.init(allocator, preprocessor);

        for (contexts) |*context| {
            context.* = .{
                .render_context = try RenderContext.init(allocator, derive, preprocessor),
            };
        }
        return .{
            .derive = derive,
            .allocator = allocator,
            .contexts = contexts,
            .renderer = try Renderer.init(allocator, xflow_file),
        };
    }

    pub fn newContext(self: *ContextManager) !*Context {
        self.lock.lock();
        defer self.lock.unlock();

        for (self.contexts, 0..) |inner_context, context_index| {
            if (!inner_context.used) {
                self.contexts[context_index].used = true;
                self.contexts[context_index].subscribeArgs = .{
                    .channel = "",
                    .force_text = true,
                    .context = null,
                };
                self.contexts[context_index].settings = .{
                    .on_open = onOpenWebSocket,
                    .on_close = onCloseWebSocket,
                    .on_message = onWebSocketMessage,
                    .context = null,
                };

                const context_pointer = &self.contexts[context_index];

                context_pointer.subscribeArgs.context = context_pointer;
                context_pointer.settings.context = context_pointer;

                return context_pointer;
            }
        }

        std.log.err("Reached more than {} connections, dropping connection", .{max_connections});
        return error.TooManyConnections;
    }

    pub fn removeContext(self: *ContextManager, context: ?*Context) void {
        _ = self;
        if (context) |inner_context| {
            inner_context.used = false;
        }
    }
};

fn onOpenWebSocket(context: ?*Context, handle: WebSockets.WsHandle) void {
    if (context) |inner_context| {
        inner_context.render_context.onUsed() catch |err| {
            std.log.warn("Failed to use render context: {}", .{err});
            return;
        };
        const render_result = GlobalContextManager.renderer.render("Home", inner_context) catch |err| {
            std.log.warn("Render Error: {}", .{err});
            return;
        };
        WebSocketHandler.write(handle, render_result, false) catch {};
    } else {
        std.log.warn("Empty context onOpenWebSocket", .{});
    }
}

fn onCloseWebSocket(context: ?*Context, uuid: isize) void {
    _ = uuid;
    GlobalContextManager.removeContext(context);
}

fn onWebSocketMessage(context: ?*Context, handle: WebSockets.WsHandle, message: []const u8, is_text: bool) void {
    _ = is_text;

    if (context) |inner_context| {
        inner_context.render_context.recieveActionPayload(message);

        const render_result = GlobalContextManager.renderer.render("Home", inner_context) catch |err| {
            std.log.warn("Render Error: {}", .{err});
            return;
        };
        WebSocketHandler.write(handle, render_result, false) catch {};
    }
}

fn onUpgrade(request: zap.Request, target_protocol: []const u8) void {
    if (!std.mem.eql(u8, target_protocol, "websocket")) {
        request.setStatus(.bad_request);
        request.sendBody("invalid upgrade protocol, expected 'websocket'") catch unreachable;
    }

    var context = GlobalContextManager.newContext() catch |err| {
        std.log.err("Failed to initialize new context: {}", .{err});
        return;
    };

    WebSocketHandler.upgrade(request.h, &context.settings) catch |err| {
        std.log.err("Upgrade failed: {}", .{err});
        return;
    };
}

fn handleRequest(request: zap.Request) void {
    request.setHeader("Content-Type", "application/wasm") catch return;
    request.sendFile("./zig-out/bin/xflow-front.wasm") catch return;
}

pub fn serve(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile, preprocessor: *Preprocessor) !void {
    GlobalContextManager = try ContextManager.init(allocator, xflow_file, preprocessor);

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
        // std.os.exit(1);
    };
    std.log.info("Listening on 0.0.0.0:{}", .{port});

    zap.start(.{
        .workers = 1,
        .threads = 1,
    });
}
