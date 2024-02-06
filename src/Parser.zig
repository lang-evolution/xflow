const std = @import("std");
const testing = std.testing;
const NormalizeRules = @import("./NormalizeRules.zig");
const Token = @import("./Token.zig");
const V = Token.Variant;
const Rule = @import("./Rule.zig");

test {
    const rules: []Rule = comptime Rule.to_rules(.{
        .{ "start", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
        .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        .{ "attributes", .{"attribute"} },
        .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    });

    // const rules_chomsky = comptime NormalizeRules.normalize(rules);

    // Rule.print_rules(rules_chomsky);
    Rule.print_rules(rules);
}
