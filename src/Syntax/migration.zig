const std = @import("std");
const testing = std.testing;
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const Separated = Parser.Separated;
const Between = Parser.Between;
const Reporter = @import("../Reporter.zig");
const Token = @import("../Token.zig");
const V = Token.Variant;
const Scanner = @import("../Scanner.zig");

pub const Migrations = struct {
   _0: Terminal(V.KEYWORD_MIGRATE),
   _1: Terminal(V.LEFT_CURLY_BRACE),
   
   _2: Terminal(V.RIGHT_CURLY_BRACE),
};
