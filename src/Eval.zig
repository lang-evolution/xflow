const std = @import("std");
const testing = std.testing;
const Location = @import("./Location.zig");
const rule = @import("./Syntax/rule.zig");
const Syntax = @import("./Syntax.zig");
const Scanner = @import("./Scanner.zig");
const Parser = @import("./Parser.zig");

const Eval = @This();

// Instead of always comparing strings we enhance performance
// by storing all names as hashes to we can super-efficiently compare u64's
// instead of strings

const Hash = u64;

pub const Value = union(enum) {
    session: u64,
    id: u64,
    string: []const u8,
};

pub const Field = struct {
    name: Hash,
    value: Value,
};

pub const Fact = struct {
    name: Hash,
    fields: std.ArrayList(Field),
};

pub const Derived = struct {
    name: Hash,
    fields: std.ArrayList(Field),
};

alloc: std.mem.Allocator,
rules: std.ArrayList(rule.Rule),
facts: std.ArrayList(Fact),

pub fn addFact(self: *Eval, fact: Fact) void {
    _ = self.facts.append(fact) catch unreachable;
}

pub fn derive(self: *Eval) std.ArrayList(Derived) {
    const derived = std.ArrayList(Derived).init(self.alloc);
    return derived;
}

pub fn init(alloc: std.mem.Allocator, file: Syntax.XFlowFile) Eval {
    var rules = std.ArrayList(rule.Rule).init(alloc);
    for (file.loc_value.definitions.loc_value) |definition| {
        switch (definition.loc_value) {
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

fn hash(src: []const u8) u64 {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    sip_hash.update(src);
    return sip_hash.finalInt();
}

test "hash" {
    try testing.expectEqual(hash("asdf"), 14566008130134881732);
    try testing.expectEqual(hash("something"), 5765773755774654586);
}

test "Deriving Facts" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();

    const rule_src = @embedFile("./parser_examples/forms.xfl");

    const scan = Scanner.init(alloc, rule_src);
    // try pretty.print(alloc, scan.lexical_errors, .{});
    const xflow_file = Parser.parseLeaky(alloc, Syntax.XFlowFile, scan.tokens.items).success_result;

    var post_id_fields = std.ArrayList(Field).init(alloc);
    try post_id_fields.append(.{ .name = hash("session"), .value = .{ .session = 100 } });
    try post_id_fields.append(.{ .name = hash("id"), .value = .{ .id = 1 } });

    var eval = init(alloc, xflow_file);
    eval.addFact(.{ .name = hash("PostId"), .fields = post_id_fields });

    // Add Fact PostId(session: 100, id: 1)
    // Add Fact PostName(session: 100, name: "Post1")
    // Add Fact PostBody(session: 100, body: "some interesting info")

    // derive
    // PostForm(session: 100, id: 1, name: "Post1", body: "..")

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
}
