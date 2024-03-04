const std = @import("std");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const rule = @import("./Syntax/rule.zig");

const Preprocessor = @This();

hashed_rules: std.ArrayList(HashedRule),
body_clauses: std.ArrayList(BodyClause),

xflow_file: Syntax.XFlowFile,
reporter: ?*Reporter,

// Instead of always comparing strings we enhance performance
// by storing all names as hashes to we can super-efficiently compare u64's
// instead of strings

pub const Hash = struct {
    hash_out: u64,
};

pub const BodyClause = struct {
    rule: Hash,
    fields: std.ArrayList(BodyField),
};

pub const BodyField = struct {
    primary_key: bool,
    field: Hash,
    ty: u8,
};

pub const HashedRule = struct {
    head_name_hash: Hash,
    head_attribute_hashes: []Hash,
    body_clause_hashes: []Hash,
};

pub fn hash(src: []const u8) Hash {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    sip_hash.update(src);
    const hash_out: u64 = sip_hash.finalInt();
    return Hash{
        .hash_out = hash_out,
        // .original = src,
    };
}

pub fn initHashedRules(allocator: std.mem.Allocator, rules: std.ArrayList(rule.Rule)) !std.ArrayList(HashedRule) {
    var hashed_rules = std.ArrayList(HashedRule).init(allocator);

    for (rules.items) |inner_rule| {
        const head = inner_rule.head;
        const name = head.name;

        const head_name_hash = hash(name.term_value.?);

        var head_attribute_hashes = std.ArrayList(Hash).init(allocator);
        for (head.attributes.sep_items) |attribute| {
            const attribute_name_hash = hash(attribute.term_value.?);
            try head_attribute_hashes.append(attribute_name_hash);
        }

        var body_clause_hashes = std.ArrayList(Hash).init(allocator);
        for (inner_rule.body.sep_items) |body_clause| {
            const body_clause_name_hash = hash(body_clause.name.term_value.?);
            try body_clause_hashes.append(body_clause_name_hash);
        }

        try hashed_rules.append(.{
            .head_name_hash = head_name_hash,
            .head_attribute_hashes = head_attribute_hashes.items,
            .body_clause_hashes = body_clause_hashes.items,
        });
    }

    return hashed_rules;
}

pub fn initBodyClauses(allocator: std.mem.Allocator, rules: std.ArrayList(rule.Rule)) !std.ArrayList(BodyClause) {
    var body_clauses = std.ArrayList(BodyClause).init(allocator);

    for (rules.items) |inner_rule| {
        for (inner_rule.body.sep_items) |body_item| {
            var body_fields = std.ArrayList(BodyField).init(allocator);
            const rule_hash = hash(body_item.name.term_value.?);
            for (body_item.attributes.sep_items) |attribute| {
                var primary_key = false;
                const field_hash = hash(attribute.name.term_value.?);
                switch (attribute.primary_key) {
                    .some => {
                        primary_key = true;
                    },
                    else => {},
                }

                var ty: u8 = 0;
                const ty_str = attribute.ty.term_value.?;
                if (std.mem.eql(u8, "Session", ty_str)) {
                    ty = 0;
                } else if (std.mem.eql(u8, "Id", ty_str)) {
                    ty = 1;
                } else if (std.mem.eql(u8, "String", ty_str)) {
                    ty = 2;
                }

                try body_fields.append(.{ .primary_key = primary_key, .field = field_hash, .ty = ty });
            }

            try body_clauses.append(.{ .rule = rule_hash, .fields = body_fields });
        }
    }

    // TODO check if all body clauses have matching types, remove duplicates

    return body_clauses;
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile, reporter: ?*Reporter) !*Preprocessor {
    const preprocessor = try allocator.create(Preprocessor);

    var rules = std.ArrayList(rule.Rule).init(allocator);
    for (xflow_file.definitions) |definition| {
        switch (definition) {
            .rule => |inner_rule| {
                try rules.append(inner_rule);
            },
            else => {},
        }
    }

    preprocessor.* = .{
        .reporter = reporter,
        .xflow_file = xflow_file,
        .hashed_rules = try initHashedRules(allocator, rules),
        .body_clauses = try initBodyClauses(allocator, rules),
    };
    return preprocessor;
}
