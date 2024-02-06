const std = @import("std");
const Token = @import("./Token.zig");

pub const RuleParam = union(enum) {
    terminal: Token.Variant,
    non_terminal: []const u8,
};

head: []const u8,
params: []RuleParam,

const Rule = @This();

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

        rules_result[current_rule] = .{ .head = rule[0], .params = &params };
        current_rule += 1;
    }

    return &rules_result;
}

pub fn print_rules(comptime rules: []Rule) void {
    for (rules) |rule| {
        std.debug.print("\nRULE: '{s}'\n", .{rule.head});
        for (rule.params) |param| {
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
