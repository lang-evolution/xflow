const std = @import("std");
const Parser = @import("./Parser.zig");
const Rule = Parser.Rule;
const RuleParam = Parser.RuleParam;

// https://en.wikipedia.org/wiki/NormalizeRules_normal_form

const MAX_RULE_COUNT = 1000;

rules: [MAX_RULE_COUNT]?Rule = undefined,
last_updated_rule: u64 = 0,

const NormalizeRules = @This();

fn push_rule(self: *NormalizeRules, rule: Rule) void {
    self.rules[self.last_updated_rule] = rule;
    self.last_updated_rule += 1;
}

fn eliminate_nonsolitary_terminals(comptime self: *NormalizeRules) void {
    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const params = rule[1];
            for (params, 0..) |param, param_index| {
                switch (param) {
                    .terminal => |term| {
                        const term_name = "ent_" ++ @tagName(term);

                        var has_rule = false;
                        for (0..self.last_updated_rule) |rule_index0| {
                            if (self.rules[rule_index0]) |rule0| {
                                if (std.mem.eql(u8, rule0[0], term_name)) {
                                    has_rule = false;
                                }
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
}

fn eliminate_more_than_two(self: *NormalizeRules) void {

    // var gen_index = 0;

    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const rule_non_terminal = rule[0];
            const params = rule[1];
            if (params.len > 2) {
                const new_params: []const RuleParam = &.{ params[0], .{ .non_terminal = "A1" } };
                self.push_rule(Rule{ rule_non_terminal, @constCast(new_params) });
                // for (params) |param| {
                //     // @compileLog(param);
                // }

                self.rules[rule_index] = null;
            }
        }
    }
}

fn eliminate_unit(comptime self: *NormalizeRules) void {
    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const rule_non_terminal = rule[0];
            const params = rule[1];
            if (params.len == 1) {
                switch (params[0]) {
                    .terminal => {},
                    .non_terminal => |non_terminal| {
                        self.rules[rule_index] = null;

                        for (0..self.last_updated_rule) |inner_rule_index| {
                            if (self.rules[inner_rule_index]) |inner_rule| {
                                const inner_rule_non_terminal = inner_rule[0];
                                const inner_params = inner_rule[1];
                                if (std.mem.eql(u8, non_terminal, inner_rule_non_terminal)) {
                                    self.push_rule(Rule{ rule_non_terminal, inner_params });
                                }
                            }
                        }
                    },
                }
            }
        }
    }
}

pub fn convert_rules_from_options(comptime self: *NormalizeRules) []Rule {
    var updated_rules: [MAX_RULE_COUNT]Rule = undefined;
    var updated_index = 0;

    for (0..self.last_updated_rule) |index| {
        const optional_rule = self.rules[index];
        if (optional_rule) |rule| {
            updated_rules[updated_index] = rule;
            updated_index += 1;
        }
    }

    return updated_rules[0..updated_index];
}

pub fn normalize(comptime rules: []Rule) []Rule {
    @setEvalBranchQuota(2000000);
    var normalize_rules = NormalizeRules{};

    for (rules) |rule| {
        normalize_rules.push_rule(rule);
    }

    normalize_rules.eliminate_nonsolitary_terminals();
    normalize_rules.eliminate_more_than_two();
    normalize_rules.eliminate_unit();

    return normalize_rules.convert_rules_from_options();
}
