const std = @import("std");
const Reporter = @import("./Reporter.zig");
const Evaluator = @import("./Evaluator.zig");
const Preprocessor = @import("./Preprocessor.zig");
const Server = @import("./Server.zig");

const Renderer = @This();

reporter: *Reporter,
preprocessor: *Preprocessor,
evaluator: *Evaluator,

pub fn render(renderer: *Renderer, session: Server.Session) ![]u8 {
    _ = renderer;
    _ = session;
    return &.{};
}

pub fn init(allocator: std.mem.Allocator, reporter: *Reporter, preprocessor: *Preprocessor, evaluator: *Evaluator) !*Renderer {
    _ = allocator;
    var renderer = .{
        .reporter = reporter,
        .preprocessor = preprocessor,
        .evaluator = evaluator,
    };

    return &renderer;
}
