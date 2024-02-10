const std = @import("std");
const Parser = @import("./Parser.zig");
const Rule = @import("./Rule.zig");
const Symbol = Rule.Symbol;
const Token = @import("./Token.zig");
const V = Token.Variant;

// https://en.wikipedia.org/wiki/NormalizeRules_normal_form

const MAX_RULE_COUNT = 1000;
const MAX_PARAM_COUNT = 1000;

rules: [MAX_RULE_COUNT]?Rule = undefined,
last_updated_rule: u64 = 0,

const NormalizeRules = @This();

// deep copies a rule and adds it
fn pushRule(self: *NormalizeRules, rule: Rule) void {
    const new_rule = rule;

    // what is below is wrong because we return a slice that goes out of scope here

    // var params: [MAX_PARAM_COUNT]Symbol = undefined;
    // var param_count: usize = 0;

    // for (new_rule.params, 0..) |param, param_index| {
    //     params[param_index] = param;
    //     param_count += 1;
    // }

    // new_rule.params = params[0..param_count];

    self.rules[self.last_updated_rule] = new_rule;

    self.last_updated_rule += 1;
}

fn eliminateNonsolitaryTerminals(comptime self: *NormalizeRules) void {
    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const params = rule.params;
            for (params, 0..) |param, param_index| {
                switch (param) {
                    .terminal => |term| {
                        const term_name = "__gen_ent_" ++ @tagName(term);

                        var has_rule = false;
                        for (0..self.last_updated_rule) |rule_index0| {
                            if (self.rules[rule_index0]) |rule0| {
                                if (std.mem.eql(u8, rule0.head, term_name)) {
                                    has_rule = false;
                                }
                            }
                        }
                        if (!has_rule) {
                            const new_params: []const Symbol = &.{.{ .terminal = term }};
                            self.pushRule(Rule{ .head = term_name, .params = @constCast(new_params) });
                        }
                        params[param_index] = .{ .non_terminal = term_name };
                    },
                    .non_terminal => {},
                }
            }
        }
    }
}

fn eliminateMoreThanTwo(comptime self: *NormalizeRules) void {
    var gen_index: usize = 0;

    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const rule_non_terminal = rule.head;
            const params = rule.params;
            if (params.len > 2) {
                {
                    const gen_index_str = std.fmt.comptimePrint("{}", .{gen_index});
                    const new_params: []const Symbol = &.{ params[0], .{ .non_terminal = "__gen_el2_" ++ gen_index_str } };
                    self.pushRule(Rule{ .head = rule_non_terminal, .params = @constCast(new_params) });
                }

                for (1..params.len - 2) |param_index| {
                    const param = params[param_index];

                    const gen_index_str_head = std.fmt.comptimePrint("{}", .{gen_index});
                    gen_index += 1;
                    const gen_index_str_body = std.fmt.comptimePrint("{}", .{gen_index});

                    const new_params: []const Symbol = &.{ param, .{ .non_terminal = "__gen_el2_" ++ gen_index_str_body } };
                    self.pushRule(Rule{ .head = "__gen_el2_" ++ gen_index_str_head, .params = @constCast(new_params) });
                }

                {
                    const gen_index_str = std.fmt.comptimePrint("{}", .{gen_index});
                    gen_index += 1;

                    const new_params: []const Symbol = &.{ params[params.len - 2], params[params.len - 1] };
                    self.pushRule(Rule{ .head = "__gen_el2_" ++ gen_index_str, .params = @constCast(new_params) });
                }

                self.rules[rule_index] = null;
            }
        }
    }
}

fn eliminateUnit(comptime self: *NormalizeRules) void {
    for (0..self.last_updated_rule) |rule_index| {
        if (self.rules[rule_index]) |rule| {
            const rule_non_terminal = rule.head;
            const params = rule.params;
            if (params.len == 1) {
                switch (params[0]) {
                    .terminal => {},
                    .non_terminal => |non_terminal| {
                        self.rules[rule_index] = null;
                        for (0..self.last_updated_rule) |inner_rule_index| {
                            if (self.rules[inner_rule_index]) |inner_rule| {
                                const inner_rule_non_terminal = inner_rule.head;
                                const inner_params = inner_rule.params;
                                if (std.mem.eql(u8, non_terminal, inner_rule_non_terminal)) {
                                    self.rules[inner_rule_index] = null;
                                    self.pushRule(Rule{ .head = rule_non_terminal, .params = inner_params });
                                }
                            }
                        }
                    },
                }
            }
        }
    }
}

pub fn convertRulesFromOptions(comptime self: *NormalizeRules) []Rule {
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
        normalize_rules.pushRule(rule);
    }

    normalize_rules.eliminateNonsolitaryTerminals();
    normalize_rules.eliminateMoreThanTwo();
    normalize_rules.eliminateUnit();

    return normalize_rules.convertRulesFromOptions();
}

const RULES: []Rule = normalize(Rule.toRules(.{
    // .{ "start", .{"relation"} },
    // .{ "relation", .{ V.IDENTIFIER, V.LEFT_BRACE, "attributes", V.RIGHT_BRACE, V.EOF } },
    // .{ "attribute", .{ V.IDENTIFIER, V.COLON, V.IDENTIFIER } },
    // .{ "attributes", .{"attribute"} },
    // .{ "attributes", .{ "attribute", V.COMMA, "attributes" } },

    .{ "one", .{ "two", "three", "four", "five" } },
    .{ "five", .{"one"} },
}));

test "rules" {
    // const normalize_rules = comptime normalize(RULES);
    // _ = normalize_rules;

    Rule.printRules(RULES);

    // Rule.printRules(normalize_rules);
}
