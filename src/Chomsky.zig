const std = @import("std");
const Parser = @import("./Parser.zig");
const Rule = Parser.Rule;
const RuleParam = Parser.RuleParam;

// https://en.wikipedia.org/wiki/Chomsky_normal_form

const MAX_RULE_COUNT = 1000;

rules: [MAX_RULE_COUNT]Rule = undefined,
last_updated_rule: u64 = 0,

const Chomsky = @This();

fn push_rule(self: *Chomsky, rule: Rule) void {
    self.rules[self.last_updated_rule] = rule;
    self.last_updated_rule += 1;
}

fn eliminate_nonsolitary_terminals(comptime self: *Chomsky) void {
    for (0..self.last_updated_rule) |rule_index| {
        const rule = self.rules[rule_index];
        const params = rule[1];
        for (params, 0..) |param, param_index| {
            switch (param) {
                .terminal => |term| {
                    const term_name = "ent_" ++ @tagName(term);

                    var has_rule = false;
                    for (0..self.last_updated_rule) |rule_index0| {
                        const rule0 = self.rules[rule_index0];
                        if (std.mem.eql(u8, rule0[0], term_name)) {
                            has_rule = false;
                        }
                    }
                    if (!has_rule) {
                        const new_params: []const RuleParam = &.{.{ .terminal = term }};
                        self.push_rule(Rule{ term_name, @constCast(new_params) });
                    }
                    params[param_index] = .{ .non_terminal = term_name };
                },
                .non_terminal => {},
            }
        }
    }
}

pub fn convert(comptime rules: []Rule) []Rule {
    @setEvalBranchQuota(2000000);
    var chomsky = Chomsky{};

    for (rules) |rule| {
        chomsky.push_rule(rule);
    }

    chomsky.eliminate_nonsolitary_terminals();
    return chomsky.rules[0..chomsky.last_updated_rule];
}
