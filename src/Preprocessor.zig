const std = @import("std");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const rule = @import("./Syntax/rule.zig");
const Parser = @import("./Parser.zig");
const Token = @import("./Token.zig");
const V = Token.Variant;
const Terminal = Parser.Terminal;

const Preprocessor = @This();

allocator: std.mem.Allocator,

hashed_rules: std.ArrayList(HashedRule),
body_clauses: std.ArrayList(BodyClause),

xflow_file: Syntax.XFlowFile,
reporter: ?*Reporter,
rules: std.ArrayList(rule.Rule),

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

    return body_clauses;
}

const CheckBodyField = struct {
    rule: Terminal(V.IDENTIFIER),
    clause_name: Terminal(V.IDENTIFIER),
    primary_key: ?Terminal(V.AT),
    field: Terminal(V.IDENTIFIER),
    ty: Terminal(V.IDENTIFIER),
    index: usize,
    attribute_len: usize,
};

fn validateType(self: *Preprocessor, ty: Terminal(V.IDENTIFIER)) !void {
    const value = ty.term_value.?;
    if (!std.mem.eql(u8, value, "String") and !std.mem.eql(u8, value, "Session") and !std.mem.eql(u8, value, "Id")) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidType(ty, "'Id' or 'Session' or 'String'");
            return error.PreprocessorInvalidType;
        }
    }
}

fn checkBodyClausesHaveMatchingTypes(self: *Preprocessor) !void {
    var check_body_fields = std.ArrayList(CheckBodyField).init(self.allocator);

    for (self.rules.items) |inner_rule| {
        for (inner_rule.body.sep_items) |body_item| {
            // _ = body_item;
            for (body_item.attributes.sep_items, 0..) |attribute, attribute_index| {
                var primary_key: ?Terminal(V.AT) = null;
                switch (attribute.primary_key) {
                    .some => |inner_primary_key| {
                        primary_key = inner_primary_key;
                    },
                    else => {},
                }

                try check_body_fields.append(.{
                    .rule = inner_rule.head.name,
                    .clause_name = body_item.name,
                    .primary_key = primary_key,
                    .field = attribute.name,
                    .ty = attribute.ty,
                    .index = attribute_index,
                    .attribute_len = body_item.attributes.sep_items.len,
                });
            }
        }
    }

    // Stuff to check

    // for a rule, all attributes need to be declared

    for (self.rules.items) |inner_rule| {
        for (inner_rule.head.attributes.sep_items) |head_attribute| {
            var is_used = false;

            for (check_body_fields.items) |field| {
                if (std.mem.eql(u8, field.rule.term_value.?, inner_rule.head.name.term_value.?) and
                    std.mem.eql(u8, field.field.term_value.?, head_attribute.term_value.?))
                {
                    is_used = true;
                }
            }

            if (!is_used) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorUndeclaredAttribute(head_attribute);
                }

                return error.PreprocessorUndeclaredAttribute;
            }
        }
    }

    for (check_body_fields.items, 0..) |field, index| {
        for (check_body_fields.items, 0..) |inner_field, inner_index| {
            if (index != inner_index) {
                try self.validateType(field.ty);
                try self.validateType(inner_field.ty);

                // for a rule, all the field names of clauses need to have same primariness and type

                if (std.mem.eql(u8, field.rule.term_value.?, inner_field.rule.term_value.?) and
                    std.mem.eql(u8, field.field.term_value.?, inner_field.field.term_value.?))
                {
                    if (!std.mem.eql(u8, field.ty.term_value.?, inner_field.ty.term_value.?)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorNamedFieldTypeMismatch(field.field, field.ty, inner_field.ty);
                        }
                        return error.PreprocessorFieldTypeMismatch;
                    }

                    if (field.primary_key) |primary_key| {
                        if (inner_field.primary_key) |_| {} else {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorNamedFieldPrimarinessMismatch(field.field, inner_field.field, primary_key);
                            }
                            return error.PreprocessorFieldPrimarinessMismatch;
                        }
                    } else {
                        if (inner_field.primary_key) |inner_primary_key| {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorNamedFieldPrimarinessMismatch(field.field, field.field, inner_primary_key);
                            }
                            return error.PreprocessorFieldPrimarinessMismatch;
                        }
                    }
                }

                // for a clause, all field indexes need to have same primariness and type (and fields need to have same length)

                if (std.mem.eql(u8, field.clause_name.term_value.?, inner_field.clause_name.term_value.?)) {
                    if (field.attribute_len != inner_field.attribute_len) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorFieldLenMismatch(field.clause_name, field.attribute_len, inner_field.clause_name, inner_field.attribute_len);
                        }
                        return error.PreprocessorFieldLenMismatch;
                    }

                    if (field.index == inner_field.index) {
                        if (!std.mem.eql(u8, field.ty.term_value.?, inner_field.ty.term_value.?)) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorIndexedFieldTypeMismatch(field.index, field.ty, inner_field.ty);
                            }
                            return error.PreprocessorFieldTypeMismatch;
                        }

                        if (field.primary_key) |primary_key| {
                            if (inner_field.primary_key) |_| {} else {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorIndexedFieldPrimarinessMismatch(field.index, inner_field.field, primary_key);
                                }
                                return error.PreprocessorFieldPrimarinessMismatch;
                            }
                        } else {
                            if (inner_field.primary_key) |inner_primary_key| {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorIndexedFieldPrimarinessMismatch(field.index, field.field, inner_primary_key);
                                }
                                return error.PreprocessorFieldPrimarinessMismatch;
                            }
                        }
                    }
                }
            }
        }
    }

    // for (check_body_fields.items, 0..) |field, index| {
    //     for (check_body_fields.items, 0..) |inner_field, inner_index| {
    //         if (index != inner_index) {
    //             if (std.mem.eql(u8, field.clause_name.term_value.?, inner_field.clause_name.term_value.?)) {
    //                     std.debug.print("mismatched primary key: {s} - {s}\n", .{field.field.term_value.?, inner_field.field.term_value.?});
    //                 if (std.mem.eql(u8, field.field.term_value.?, inner_field.field.term_value.?)) {
    //                     var found_error = false;

    //                     if (field.primary_key) |primary_key| {
    //                         _ = primary_key;
    //                         if (inner_field.primary_key) |_| {} else {
    //                             // error
    //                             std.debug.print("mismatched primary key\n", .{});
    //                             found_error = true;
    //                         }
    //                     } else {
    //                         if (inner_field.primary_key) |inner_primary_key| {
    //                             _ = inner_primary_key;
    //                             // error
    //                             std.debug.print("mismatched primary key\n", .{});
    //                             found_error = true;
    //                         }
    //                     }

    //                     if (found_error) {
    //                         return error.PreprocessorFieldConflict;
    //                     }
    //                 }
    //             }
    //         }
    //     }
    // }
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
        .allocator = allocator,
        .rules = rules,
        .reporter = reporter,
        .xflow_file = xflow_file,
        .hashed_rules = try initHashedRules(allocator, rules),
        .body_clauses = try initBodyClauses(allocator, rules),
    };
    try preprocessor.checkBodyClausesHaveMatchingTypes();
    return preprocessor;
}
