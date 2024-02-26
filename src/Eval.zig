const std = @import("std");
const Location = @import("./Location.zig");
const rule = @import("./Syntax/rule.zig");
const Syntax = @import("./Syntax.zig");

const Eval = @This();

pub const Value = union(enum) {
    session: u64,
    id: u64,
    string: []const u8,
};

pub const Field = struct {
    name: []const u8,
    value: Value,
};

pub const Fact = struct {
    name: []const u8,
    fields: std.ArrayList(Field),
};

pub const Derived = struct {
    name: []const u8,
    fields: std.ArrayList(Field),
};

alloc: std.mem.Allocator,
rules: std.ArrayList(rule.Rule),
facts: std.ArrayList(Fact),

fn addFact(self: *Eval, fact: Fact) void {
    _ = self.facts.append(fact) catch unreachable;
}

fn derive(self: *Eval) std.ArrayList(Derived) {
    const derived = std.ArrayList(Derived).init(self.alloc);
    return derived;
}

pub fn init(alloc: std.mem.Allocator, file: Syntax.XFlowFile) Eval {
    var rules = std.ArrayList(rule.Rule).init(alloc);
    for (file.loc_value.definitions.loc_value) |definition| {
        switch (definition) {
            .rule => |inner_rule| {
                _ = rules.append(inner_rule) catch unreachable;
            },
            else => {},
        }
    }

    return Eval{
        .alloc = alloc,
        .rules = rules,
        .facts = std.ArrayList(Fact).init(alloc),
    };
}

// test "Deriving Facts" {
//     const rule: Rule = .{
//         .head = "PostForm",
//         .fields = &.{
//             "session",
//             "id",
//             "name",
//             "body",
//         },
//     };

//     _ = rule;
// }
