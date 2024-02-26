const std = @import("std");
const testing = std.testing;
const syn_expr = @import("../Syntax/expr.zig");
const LOC = @import("../Location.zig").LOC;
const Lean = @import("../Lean.zig");
const Scanner = @import("../Scanner.zig");
const Parser = @import("../Parser.zig");
const pretty = @import("pretty");
const Terminal = Parser.Terminal;
const Token = @import("../Token.zig");
const V = Token.Variant;

const Property = std.ArrayList(LOC([]const u8));

pub fn dontignore() void {}

fn leanProperty(alloc: std.mem.Allocator, property: syn_expr.Property) Property {
    const identifiers = Lean.flatten(alloc, Terminal(V.IDENTIFIER), property);
    var lexemes = std.ArrayList(LOC([]const u8)).init(alloc);

    for (identifiers.items) |identifier| {
        _ = lexemes.append(.{ .loc_value = identifier.loc_value.term_value.?, .location = identifier.location }) catch unreachable;
    }

    _ = pretty.print(alloc, identifiers, .{}) catch unreachable;

    return lexemes;
}

test {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = "asdf.something.else";

    const tokens = Scanner.init(alloc, rule_src).tokens;
    const property = Parser.parseLeaky(alloc, syn_expr.End(syn_expr.Property), tokens.items).success_result;

    _ =property;
    // try pretty.print(alloc, leanProperty(alloc, property.loc_value.expr), .{});

}
