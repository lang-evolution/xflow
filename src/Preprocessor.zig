const std = @import("std");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const rule = @import("./Syntax/rule.zig");
const html = @import("./Syntax/html.zig");
const expr = @import("./Syntax/expr.zig");
const Parser = @import("./Parser.zig");
const Token = @import("./Token.zig");
const Location = @import("./Location.zig");
const template = @import("./Syntax/template.zig");
const V = Token.Variant;
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const optToOpt = Parser.optToOpt;

const Preprocessor = @This();

allocator: std.mem.Allocator,

hashed_rules: std.ArrayList(HashedRule),
body_clauses: std.ArrayList(BodyClause),
check_body_fields: std.ArrayList(CheckBodyField),

xflow_file: Syntax.XFlowFile,
reporter: ?*Reporter,
rules: std.ArrayList(rule.Rule),
templates: std.ArrayList(template.Template),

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

pub const Type = union(enum) {
    simple: expr.Property,
    builtin: []const u8,
    query: QueryType,
};

pub const QueryType = struct {
    rule_name: []const u8,
    def_location: Location,
};

const Variable = struct {
    name: Terminal(V.IDENTIFIER),
    ty: Type,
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

fn initCheckBodyField(allocator: std.mem.Allocator, rules: std.ArrayList(Syntax.Rule)) !std.ArrayList(CheckBodyField) {
    var check_body_fields = std.ArrayList(CheckBodyField).init(allocator);

    for (rules.items) |inner_rule| {
        for (inner_rule.body.sep_items) |body_item| {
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

    return check_body_fields;
}

// A type can be either String, Id, Session, HTML or <RuleHeadName>.Item

fn validateType(self: *Preprocessor, ty: expr.Property) !void {
    if (ty.sep_items.len == 1) {
        const term_value = ty.sep_items[0].term_value.?;
        if (!isValidClauseType(term_value) and !std.mem.eql(u8, term_value, "HTML")) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorInvalidType(ty.sep_items[0].location);
            }
            return error.PreprocessorInvalidType;
        }
    } else if (ty.sep_items.len == 2 and std.mem.eql(u8, ty.sep_items[1].term_value.?, "Item")) {
        const term_value = ty.sep_items[0].term_value.?;
        var found_valid_rule = false;
        var valid_rules = std.ArrayList([]const u8).init(self.allocator);

        for (self.rules.items) |inner_rule| {
            const rule_name = inner_rule.head.name.term_value.?;
            if (std.mem.eql(u8, term_value, rule_name)) {
                found_valid_rule = true;
            }
            try valid_rules.append(rule_name);
        }

        if (!found_valid_rule) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorInvalidItemType(ty.sep_items[0].location, valid_rules.items);
            }
            return error.PreprocessorInvalidItemType;
        }
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidType(Location.range(ty.sep_items[0].location, ty.sep_items[ty.sep_items.len - 1].location));
        }
        return error.PreprocessorInvalidType;
    }
}

fn validateDotProperty(self: *Preprocessor, base: Terminal(V.IDENTIFIER), property: Terminal(V.IDENTIFIER), outer_ty: Type) !Type {
    // Another validation already checks that types with length 2 have the "Item" property
    // if (ty.sep_items.len == 2 and std.mem.eql(u8, ty.sep_items[1].term_value.?, "Item")) {

    switch (outer_ty) {
        .builtin => |ty_name| {
            if (self.reporter) |reporter| {
                try reporter.preprocessorInvalidPropType(ty_name, base.location);
            }
            return error.PreprocessorInvalidPropType;
        },
        .query => |query| {
            var valid_ty_exists = false;
            var valid_attribute_names = std.StringHashMap(void).init(self.allocator);
            for (self.check_body_fields.items) |check_body_field| {
                if (std.mem.eql(u8, query.rule_name, check_body_field.rule.term_value.?)) {
                    valid_ty_exists = true;
                    try valid_attribute_names.put(check_body_field.field.term_value.?, {});

                    if (std.mem.eql(u8, property.term_value.?, check_body_field.field.term_value.?)) {
                        const sep_items = try self.allocator.dupe(Terminal(V.IDENTIFIER), &.{check_body_field.ty});
                        return .{ .simple = .{ .sep_items = sep_items } };
                    }
                }
            }

            if (valid_ty_exists) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorInvalidQueryPropType(try typeToString(self.allocator, outer_ty), property.term_value.?, try stringHashMapToSlice(self.allocator, valid_attribute_names), property.location);
                }
                return error.PreprocessorInvalidQueryPropType;
            } else {
                // We should not be given invalid types
                std.debug.print("internal error - validateDotProperty recieved invalid type", .{});
                return error.PreprocessorInvalidExistingType;
            }
            // if (self.reporter) |reporter| {
            //     try reporter.preprocessorInvalidQueryPropType(query_type.rule_name, base.location);
            // }
            // return error.PreprocessorInvalidQueryPropType;
        },
        .simple => |ty| {
            if (ty.sep_items.len == 2) {
                const term_value = ty.sep_items[0].term_value.?;
                var valid_properties = std.StringHashMap(void).init(self.allocator);

                for (self.check_body_fields.items) |check_body_field| {
                    const rule_name = check_body_field.rule.term_value.?;

                    if (std.mem.eql(u8, term_value, rule_name)) {
                        if (std.mem.eql(u8, check_body_field.field.term_value.?, property.term_value.?)) {
                            const sep_items = try self.allocator.dupe(Terminal(V.IDENTIFIER), &.{check_body_field.ty});
                            return .{ .simple = .{ .sep_items = @constCast(sep_items) } };
                        }
                        try valid_properties.put(check_body_field.field.term_value.?, {});
                    }
                }

                if (self.reporter) |reporter| {
                    try reporter.preprocessorInvalidRulePropType(ty.sep_items[0], property, try stringHashMapToSlice(self.allocator, valid_properties));
                }
                return error.PreprocessorInvalidRulePropType;
            } else {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorInvalidPropType(ty.sep_items[0].term_value.?, base.location);
                }
                return error.PreprocessorInvalidPropType;
            }
        },
    }
}

fn validateValue(self: *Preprocessor, value: expr.Value, variables: []const Variable) !Type {
    switch (value) {
        .quote => {
            return .{ .builtin = "String" };
        },
        .non_quote_value => |non_quote_value| {

            // only support the builtin gen_id() function for now

            var is_function = false;
            var invalid_function = false;
            switch (non_quote_value.call_w_braces) {
                .some => |call_w_braces| {
                    is_function = true;
                    switch (call_w_braces.call) {
                        .some => {
                            invalid_function = true;
                        },
                        .none => {},
                    }
                },
                .none => {},
            }

            const items = non_quote_value.property.sep_items;

            if (is_function) {
                if (items.len != 1 or !std.mem.eql(u8, items[0].term_value.?, "gen_id")) {
                    invalid_function = true;
                }
            }

            if (invalid_function) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorUnsupportedFunction(Location.range(items[0].location, items[items.len - 1].location));
                }
                return error.PreprocessorUnsupportedFunction;
            } else if (is_function) {
                return .{ .builtin = "Id" };
            } else {
                if (items.len == 1 or items.len == 2) {
                    const item = items[0];

                    var found_variable_ty: ?Type = null;
                    for (variables) |variable| {
                        if (std.mem.eql(u8, variable.name.term_value.?, item.term_value.?)) {
                            found_variable_ty = variable.ty;
                        }
                    }

                    if (found_variable_ty) |inner_found_variable_ty| {
                        if (items.len == 2) {
                            return try self.validateDotProperty(items[0], items[1], inner_found_variable_ty);
                        }
                        return inner_found_variable_ty;
                    } else {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorUndeclaredSingleVar(item.location);
                        }
                        return error.PreprocessorUndeclaredSingleVar;
                    }
                } else {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorMaxOneProperty(Location.range(items[0].location, items[items.len - 1].location));
                    }
                    return error.PreprocessorMaxOneProperty;
                }
            }
        },
    }
}

fn terminalToValue(allocator: std.mem.Allocator, terminal: Terminal(V.IDENTIFIER)) !expr.Value {
    const sep_items: []const Terminal(V.IDENTIFIER) = try allocator.dupe(Terminal(V.IDENTIFIER), &.{terminal});
    const property: expr.Property = .{ .sep_items = @constCast(sep_items) };
    return .{ .non_quote_value = .{ .property = property, .call_w_braces = .none } };
}

fn stringHashMapToSlice(allocator: std.mem.Allocator, hash_map: std.StringHashMap(void)) ![]const []const u8 {
    var array_list = std.ArrayList([]const u8).init(allocator);
    var iter = hash_map.keyIterator();
    while (iter.next()) |item| {
        try array_list.append(item.*);
    }
    return array_list.items;
}

fn calcValueLocation(value: expr.Value) Location {
    switch (value) {
        .quote => |quote| {
            return quote.location;
        },
        .non_quote_value => |non_quote_value| {
            const start = non_quote_value.property.sep_items[0].location;
            var end = non_quote_value.property.sep_items[non_quote_value.property.sep_items.len - 1].location;

            switch (non_quote_value.call_w_braces) {
                .some => |call_w_braces| {
                    end = call_w_braces._1.location;
                },
                .none => {},
            }

            return Location.range(start, end);
        },
    }
}

pub fn typeToString(allocator: std.mem.Allocator, ty: Type) ![]const u8 {
    switch (ty) {
        .builtin => |builtin| {
            return builtin;
        },
        .simple => |simple| {
            if (simple.sep_items.len == 1) {
                return simple.sep_items[0].term_value.?;
            } else if (simple.sep_items.len == 2) {
                return try std.mem.concat(allocator, u8, &.{ simple.sep_items[0].term_value.?, ".", simple.sep_items[1].term_value.? });
            }
        },
        .query => |query| {
            return try std.mem.concat(allocator, u8, &.{ query.rule_name, ".Query" });
        },
    }

    unreachable;
}

fn validateQuery(self: *Preprocessor, query: expr.Query, variables: []const Variable) !QueryType {
    var valid_head_clause: ?[]const u8 = null;
    var valid_rule_head_names = std.ArrayList([]const u8).init(self.allocator);
    for (self.rules.items) |inner_rule| {
        const rule_head_name = inner_rule.head.name.term_value.?;
        if (std.mem.eql(u8, rule_head_name, query.head_clause_name.term_value.?)) {
            valid_head_clause = rule_head_name;
        }
        try valid_rule_head_names.append(rule_head_name);
    }

    if (valid_head_clause) |inner_valid_head_clause| {
        const bind_val = query.bind_vals;

        if (optToOpt(expr.QueryVals, bind_val.query_vals)) |query_vals| {
            for (query_vals.sep_items) |query_val| {
                const field_name = query_val.name;
                var field_ty: ?Type = null;
                var field_ty_location: ?Location = null;

                var actual_attribute_type: ?[]const u8 = null;

                var valid_attributes = std.StringHashMap(void).init(self.allocator);
                for (self.check_body_fields.items) |check_body_field| {
                    if (std.mem.eql(u8, check_body_field.rule.term_value.?, inner_valid_head_clause)) {
                        try valid_attributes.put(check_body_field.field.term_value.?, {});

                        if (std.mem.eql(u8, check_body_field.field.term_value.?, field_name.term_value.?)) {
                            actual_attribute_type = check_body_field.ty.term_value.?;
                        }
                    }
                }

                if (actual_attribute_type) |inner_actual_attribute_type| {
                    switch (query_val.op_value) {
                        .some => |op_value| {
                            field_ty = try self.validateValue(op_value.value, variables);
                            field_ty_location = calcValueLocation(op_value.value);
                        },
                        .none => {
                            field_ty = try self.validateValue(try terminalToValue(self.allocator, field_name), variables);
                            field_ty_location = field_name.location;
                        },
                    }

                    var attribute_type_matches = false;
                    for (self.check_body_fields.items) |check_body_field| {
                        if (std.mem.eql(u8, check_body_field.rule.term_value.?, inner_valid_head_clause)) {
                            if (std.mem.eql(u8, check_body_field.field.term_value.?, field_name.term_value.?)) {
                                switch (field_ty.?) {
                                    .simple => |simple| {
                                        if (simple.sep_items.len == 1 and
                                            std.mem.eql(u8, check_body_field.ty.term_value.?, simple.sep_items[0].term_value.?))
                                        {
                                            attribute_type_matches = true;
                                        }
                                    },
                                    .builtin => |builtin| {
                                        if (std.mem.eql(u8, check_body_field.ty.term_value.?, builtin)) {
                                            attribute_type_matches = true;
                                        }
                                    },
                                    else => {},
                                }
                            }
                        }
                    }

                    if (!attribute_type_matches) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorWrongQueryPropType(try typeToString(self.allocator, field_ty.?), inner_actual_attribute_type, field_ty_location.?);
                        }
                        return error.PreprocessorWrongQueryPropType;
                    }
                } else {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorNonExistantQueryProp(query.head_clause_name, field_name, try stringHashMapToSlice(self.allocator, valid_attributes));
                    }
                    return error.PreprocessorNonExistantQueryProp;
                }

                // TODO ensure field type matches attribute of rule
            }
        }

        return .{
            .rule_name = inner_valid_head_clause,
            .def_location = query.head_clause_name.location,
        };
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidQueryName(query.head_clause_name, valid_rule_head_names.items);
        }
        return error.PreprocessorInvalidQueryName;
    }
}

fn validateDeleteExpr(self: *Preprocessor, delete_expr: expr.DeleteExpr, variables: []const Variable) !void {
    const location = calcValueLocation(delete_expr);
    switch (delete_expr) {
        .non_quote_value => |non_quote_value| {
            switch (non_quote_value.call_w_braces) {
                .some => {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorCannotDeleteFunction(location);
                    }
                    return error.PreprocessorCannotDeleteFunction;
                },
                .none => {
                    if (non_quote_value.property.sep_items.len == 1) {
                        const property = non_quote_value.property.sep_items[0];
                        var matching_variable_type: ?Type = null;
                        for (variables) |variable| {
                            if (std.mem.eql(u8, variable.name.term_value.?, property.term_value.?)) {
                                matching_variable_type = variable.ty;
                            }
                        }

                        if (matching_variable_type) |inner_matching_variable_type| {
                            switch (inner_matching_variable_type) {
                                .query => {
                                    // Nothing to do
                                },
                                else => {
                                    if (self.reporter) |reporter| {
                                        try reporter.preprocessorDeleteInvalidType(try typeToString(self.allocator, inner_matching_variable_type), location);
                                    }
                                    return error.PreprocessorDeleteInvalidType;
                                },
                            }
                        } else {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorUndeclaredSingleVar(location);
                            }
                            return error.PreprocessorUndeclaredSingleVar;
                        }
                    } else {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorCannotDeleteProperty(location);
                        }
                        return error.PreprocessorCannotDeleteProperty;
                    }
                },
            }
        },
        .quote => |quote| {
            if (self.reporter) |reporter| {
                try reporter.preprocessorCannotDeleteString(quote.location);
            }
            return error.PreprocessorCannotDeleteString;
        },
    }
}

fn validateBodyClause(self: *Preprocessor, var_name: Terminal(V.IDENTIFIER)) !CheckBodyField {
    var found_body_clause_ty: ?CheckBodyField = null;
    var valid_body_clauses = std.StringHashMap(void).init(self.allocator);
    for (self.check_body_fields.items) |check_body_field| {
        if (std.mem.eql(u8, var_name.term_value.?, check_body_field.clause_name.term_value.?)) {
            found_body_clause_ty = check_body_field;
        }
        try valid_body_clauses.put(check_body_field.clause_name.term_value.?, {});
    }
    if (found_body_clause_ty) |ty| {
        return ty;
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidBodyClause(var_name, try stringHashMapToSlice(self.allocator, valid_body_clauses));
        }
        return error.PreprocessorInvalidBodyClause;
    }
}
fn validateSaveStruct(self: *Preprocessor, save_struct_expr: expr.SaveStruct, variables: []const Variable) !void {
    const check_body_field = try self.validateBodyClause(save_struct_expr.name);

    if (check_body_field.attribute_len != save_struct_expr.params.sep_items.len) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorClauseLenMismatch(save_struct_expr.name, check_body_field.attribute_len, save_struct_expr.params.sep_items.len);
        }
        return error.PreprocessorInvalidBodyClause;
    } else {
        for (save_struct_expr.params.sep_items, 0..) |value, value_index| {
            var type_is_valid = false;
            var actual_type_str: ?[]const u8 = null;

            const ty = try self.validateValue(value, variables);
            const ty_to_str = try typeToString(self.allocator, ty);

            for (self.check_body_fields.items) |inner_check_body_field| {
                if (std.mem.eql(u8, save_struct_expr.name.term_value.?, inner_check_body_field.clause_name.term_value.?) and
                    value_index == inner_check_body_field.index)
                {
                    const other_ty = .{ .builtin = inner_check_body_field.ty.term_value.? };
                    const other_ty_to_str = try typeToString(self.allocator, other_ty);
                    actual_type_str = other_ty_to_str;

                    if (std.mem.eql(u8, ty_to_str, other_ty_to_str)) {
                        type_is_valid = true;
                    }
                }
            }

            if (!type_is_valid) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorWrongQueryPropType(ty_to_str, actual_type_str.?, calcValueLocation(value));
                }
                return error.PreprocessorWrongQueryPropType;
            }
        }
    }
}

fn validateSaveExpr(self: *Preprocessor, save_expr: expr.SaveExpr, variables: []const Variable) !void {
    var updated_variables = std.ArrayList(Variable).init(self.allocator);
    try updated_variables.appendSlice(variables);
    try updated_variables.append(.{
        .name = .{ .term_value = "_value" },
        .ty = .{ .builtin = "String" },
    });

    for (save_expr.ptr.sep_items) |inner_save_expr| {
        switch (inner_save_expr) {
            .ident => |ident| {
                var matching_ty: ?Type = null;
                for (updated_variables.items) |variable| {
                    if (std.mem.eql(u8, ident.ident.term_value.?, variable.name.term_value.?)) {
                        matching_ty = variable.ty;
                    }
                }

                if (matching_ty) |inner_matching_ty| {
                    switch (inner_matching_ty) {
                        .query => {
                            // Nothing to do
                        },
                        else => {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorWrongQueryPropType(try typeToString(self.allocator, inner_matching_ty), "<HeadClause>.Query", ident.ident.location);
                            }
                            return error.PreprocessorWrongQueryPropType;
                        },
                    }
                } else {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorUndeclaredSingleVar(ident.ident.location);
                    }
                    return error.PreprocessorUndeclaredSingleVar;
                }

                _ = try self.validateBodyClause(ident.var_name);
            },
            .query => |query| {
                _ = try self.validateQuery(query.query, updated_variables.items);
                _ = try self.validateBodyClause(query.var_name);
            },
            .str => |str| {
                try self.validateSaveStruct(str, updated_variables.items);
            },
        }
    }
}

fn validateAttributes(self: *Preprocessor, attributes: Optional([]html.Attribute), variables: []const Variable) ![]const Variable {
    var new_variables = std.ArrayList(Variable).init(self.allocator);
    try new_variables.appendSlice(variables);

    switch (attributes) {
        .some => |inner_attributes| {
            for (inner_attributes) |attribute| {
                switch (attribute) {
                    .basic => {},
                    .keyword => |keyword_attribute| {
                        switch (keyword_attribute) {
                            .bind_attr => |bind_attribute| {
                                _ = try self.validateValue(bind_attribute.bind_expr, new_variables.items);
                            },
                            .init_attr => |init_attribute| {
                                for (init_attribute.bind_expr.sep_items) |init_as| {
                                    const ty = try self.validateValue(init_as.value, new_variables.items);
                                    try new_variables.append(.{
                                        .name = init_as.var_name,
                                        .ty = ty,
                                    });
                                }
                            },
                            .for_attr => |for_attribute| {
                                const query_type = try self.validateQuery(for_attribute.bind_expr.query_expr, new_variables.items);
                                try new_variables.append(.{
                                    .name = for_attribute.bind_expr.loop_var,
                                    .ty = .{ .query = query_type },
                                });
                            },
                            .delete_attr => |delete_attribute| {
                                try self.validateDeleteExpr(delete_attribute.bind_expr, new_variables.items);
                            },
                            .save_attr => |save_attr| {
                                try self.validateSaveExpr(save_attr.bind_expr, new_variables.items);
                            },
                        }
                    },
                }
            }
        },
        .none => {},
    }

    return new_variables.items;
}

fn validateRef(self: *Preprocessor, ref: Terminal(V.TEMPLATE_REF), args: Optional(html.RefArgs), variables: []const Variable, delayed: bool, template_call_args_location: Location) !void {
    var valid_template_names = std.ArrayList([]const u8).init(self.allocator);
    var matching_template: ?template.Template = null;

    for (self.templates.items) |inner_template| {
        if (std.mem.eql(u8, ref.term_value.?, inner_template.name.term_value.?)) {
            matching_template = inner_template;
        }
        try valid_template_names.append(inner_template.name.term_value.?);
    }

    if (matching_template) |inner_matching_template| {
        const template_args_location = Location.range(inner_matching_template._1.location, inner_matching_template._2.location);
        
        if (delayed) {
            if (optToOpt(template.TemplateArgs, inner_matching_template.args)) |inner_args| {
                if (inner_args.sep_items.len < 1 or inner_args.sep_items[0].ty.sep_items.len != 1 or
                    !std.mem.eql(u8, inner_args.sep_items[0].ty.sep_items[0].term_value.?, "HTML"))
                {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorTemplateMissingChildrenArg(ref, template_args_location);
                    }
                    return error.PreprocessorTemplateMissingChildrenArg;
                }
            } else {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorTemplateMissingChildrenArg(ref, template_args_location);
                }
                return error.PreprocessorTemplateMissingChildrenArg;
            }
        }

        var template_args = std.ArrayList(template.TemplateArg).init(self.allocator);
        var call_args = std.ArrayList(expr.Value).init(self.allocator);

        if (optToOpt(template.TemplateArgs, inner_matching_template.args)) |inner_template_args| {
            for (inner_template_args.sep_items, 0..) |template_arg, template_arg_index| {
                // Skip the 'children: HTML' arg since it's added later
                if (!delayed or template_arg_index != 0) {
                    try template_args.append(template_arg);
                }
            }
        }

        if (optToOpt(html.RefArgs, args)) |inner_args| {
            try call_args.appendSlice(inner_args.sep_items);
        }

        if (template_args.items.len != call_args.items.len) {
            if (delayed) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorDelayedTemplateArgLenMismatch(ref, template_args.items.len, call_args.items.len, template_args_location, template_call_args_location);
                }
                return error.PreprocessorDelayedTemplateArgLenMismatch;
            } else {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorImmediateTemplateArgLenMismatch(ref, template_args.items.len, call_args.items.len, template_args_location, template_call_args_location);
                }
                return error.PreprocessorImmediateTemplateArgLenMismatch;
            }
        } else {
            for (template_args.items, call_args.items) |template_arg, call_arg| {
                const call_arg_ty = try self.validateValue(call_arg, variables);
                const call_arg_ty_str = try typeToString(self.allocator, call_arg_ty);
                const template_arg_ty = .{ .simple = template_arg.ty };
                const template_arg_ty_str = try typeToString(self.allocator, template_arg_ty);

                if (!std.mem.eql(u8, call_arg_ty_str, template_arg_ty_str)) {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorWrongQueryPropType(call_arg_ty_str, template_arg_ty_str, calcValueLocation(call_arg));
                    }
                    return error.PreprocessorWrongQueryPropType;
                }
            }
        }
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorUndeclaredTemplateName(ref, valid_template_names.items);
        }
        return error.PreprocessorUndeclaredTemplateName;
    }
}

fn validateHtml(self: *Preprocessor, inner_html: html.HTML, variables: []const Variable) !void {
    switch (inner_html) {
        .immediate_el => |immediate_el| {
            _ = try self.validateAttributes(immediate_el.attributes, variables);
        },
        .delayed_el => |delayed_el| {
            const updated_variables = try self.validateAttributes(delayed_el.attributes, variables);
            for (delayed_el.children) |child| {
                try self.validateHtml(child.*, updated_variables);
            }
        },
        .embedded_value => |embedded_value| {
            _ = try self.validateValue(embedded_value.value, variables);
        },
        .quoted_text => {},
        .immediate_ref => |immediate_ref| {
            const template_call_args_location = Location.range(immediate_ref._1.location, immediate_ref._2.location);
            try self.validateRef(immediate_ref.ref, immediate_ref.args, variables, false, template_call_args_location);
        },
        .delayed_ref => |delayed_ref| {
            const template_call_args_location = Location.range(delayed_ref._1.location, delayed_ref._2.location);
            try self.validateRef(delayed_ref.B_match_open, delayed_ref.args, variables, true, template_call_args_location);
            for (delayed_ref.children) |child| {
                try self.validateHtml(child.*, variables);
            }
        },
    }
}

fn validateTemplates(self: *Preprocessor) !void {
    for (self.templates.items, 0..) |inner_template, inner_template_index| {
        for (self.templates.items, 0..) |inner2_template, inner2_template_index| {
            if (inner_template_index != inner2_template_index and std.mem.eql(u8, inner_template.name.term_value.?, inner2_template.name.term_value.?)) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorDuplicateTemplateName(inner_template.name, inner2_template.name);
                }
                return error.PreprocessorDuplicateTemplateName;
            }
        }

        var variables = std.ArrayList(Variable).init(self.allocator);

        try variables.append(.{
            .name = .{
                .variant = V.IDENTIFIER,
                .term_value = "session",
                .location = Location.zero,
            },
            .ty = .{
                .builtin = "Session",
            },
        });

        switch (inner_template.args) {
            .some => |args| {
                for (args.sep_items, 0..) |arg, arg_index| {
                    for (args.sep_items, 0..) |inner_arg, inner_arg_index| {
                        if (arg_index != inner_arg_index and std.mem.eql(u8, arg.name.term_value.?, inner_arg.name.term_value.?)) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorDuplicateTemplateArg(arg.name, inner_arg.name);
                            }
                            return error.PreprocessorDuplicateTemplateArg;
                        }
                    }

                    try self.validateType(arg.ty);

                    try variables.append(.{ .name = arg.name, .ty = .{ .simple = arg.ty } });
                }
            },
            .none => {},
        }

        try self.validateHtml(inner_template.html, variables.items);
    }
}

fn isValidClauseType(value: []const u8) bool {
    return std.mem.eql(u8, value, "String") or std.mem.eql(u8, value, "Session") or std.mem.eql(u8, value, "Id");
}

fn validateClauseType(self: *Preprocessor, ty: Terminal(V.IDENTIFIER)) !void {
    const value = ty.term_value.?;
    if (!isValidClauseType(value)) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidClauseType(ty, "'Id' or 'Session' or 'String'");
            return error.PreprocessorInvalidClauseType;
        }
    }
}

fn validateRules(self: *Preprocessor) !void {

    // for a rule, all attributes need to be declared

    for (self.rules.items) |inner_rule| {
        for (inner_rule.head.attributes.sep_items) |head_attribute| {
            var is_used = false;

            for (self.check_body_fields.items) |field| {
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

    for (self.check_body_fields.items, 0..) |field, index| {
        for (self.check_body_fields.items, 0..) |inner_field, inner_index| {
            if (index != inner_index) {
                try self.validateClauseType(field.ty);
                try self.validateClauseType(inner_field.ty);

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
}

pub fn init(allocator: std.mem.Allocator, xflow_file: Syntax.XFlowFile, reporter: ?*Reporter) !*Preprocessor {
    const preprocessor = try allocator.create(Preprocessor);

    var rules = std.ArrayList(rule.Rule).init(allocator);
    var templates = std.ArrayList(template.Template).init(allocator);
    for (xflow_file.definitions) |definition| {
        switch (definition) {
            .rule => |inner_rule| {
                try rules.append(inner_rule);
            },
            .template => |inner_template| {
                try templates.append(inner_template);
            },
        }
    }

    preprocessor.* = .{
        .allocator = allocator,
        .rules = rules,
        .templates = templates,
        .reporter = reporter,
        .xflow_file = xflow_file,
        .hashed_rules = try initHashedRules(allocator, rules),
        .body_clauses = try initBodyClauses(allocator, rules),
        .check_body_fields = try initCheckBodyField(allocator, rules),
    };
    try preprocessor.validateRules();
    try preprocessor.validateTemplates();
    return preprocessor;
}
