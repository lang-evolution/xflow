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
    _ = self;

    // var updated_rules: [MAX_RULE_COUNT]Rule = undefined;
    // var last_updated_rule = 0;

    // for (self.rules) |rule| {
    // }

    // self.rules = updated_rules[0..last_updated_rule];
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
