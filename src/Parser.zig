const std = @import("std");
const testing = std.testing;
const NormalizeRules = @import("./NormalizeRules.zig");
const Token = @import("./Token.zig");
const V = Token.Variant;

pub const RuleParam = union(enum) {
    terminal: Token.Variant,
    non_terminal: []const u8,
};

pub fn to_rule_param(comptime value: anytype) RuleParam {
    const T = @TypeOf(value);
    if (T == Token.Variant) {
        return .{ .terminal = value };
    } else {
        return .{ .non_terminal = value };
    }
}

fn struct_size(value: anytype) comptime_int {
    return @typeInfo(@TypeOf(value)).Struct.fields.len;
}

pub fn to_rules(comptime rules: anytype) []Rule {
    const rule_count = struct_size(rules);
    var rules_result: [rule_count]Rule = undefined;
    var current_rule: u64 = 0;

    for (rules) |rule| {
        const param_count = struct_size(rule[1]);
        var params: [param_count]RuleParam = undefined;
        var current_param: u64 = 0;

        for (rule[1]) |param| {
            params[current_param] = to_rule_param(param);
            current_param += 1;
        }

        rules_result[current_rule] = .{ rule[0], &params };
        current_rule += 1;
    }

    return &rules_result;
}

pub fn print_rules(comptime rules: []Rule) void {
    for (rules) |rule| {
        std.debug.print("\nRULE: '{s}'\n", .{rule[0]});
        for (rule[1]) |param| {
            switch (param) {
                .terminal => |term| {
                    std.debug.print("    terminal: '{}'\n", .{term});
                },
                .non_terminal => |non| {
                    std.debug.print("    non_terminal: '{s}'\n", .{non});
                },
            }
        }
    }
}

pub const Rule = struct {
    []const u8,
    []RuleParam,
};

test {
    const rules: []Rule = comptime to_rules(.{
        .{ "start", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE } },
        .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
        .{ "attributes", .{"attribute"} },
        .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },
    });

    const rules_chomsky = comptime NormalizeRules.normalize(rules);

    print_rules(rules_chomsky);
}
