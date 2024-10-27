const std = @import("std");
const pretty = @import("pretty");
const Syntax = @import("./Syntax.zig");
const Reporter = @import("./Reporter.zig");
const Importer = @import("./Importer.zig");
const rule = @import("./Syntax/rule.zig");
const html = @import("./Syntax/html.zig");
const expr = @import("./Syntax/expr.zig");
const Parser = @import("./Parser.zig");
const Token = @import("./Token.zig");
const Location = @import("./Location.zig");
const template = @import("./Syntax/template.zig");
const function = @import("./Syntax/function.zig");
const import = @import("./Syntax/import.zig");
const Test = @import("./Syntax/test.zig").Test;
const Migrator = @import("./Migrator.zig");
const BuiltinFunctions = @import("./BuiltinFunctions.zig");
const V = Token.Variant;
const Terminal = Parser.Terminal;
const Optional = Parser.Optional;
const optToOpt = Parser.optToOpt;

const Preprocessor = @This();
// pub const builtin_string_len = 1024;
pub const builtin_string_len = 512;
pub const max_fields = 32;

allocator: std.mem.Allocator,

body_clauses: std.ArrayList(BodyClause),
check_body_fields: std.ArrayList(CheckBodyField),
id_instances: std.ArrayList(IdInstanceScan),
single_save_id_instances: std.ArrayList([]const u8),
inside_save: ?*const expr.SaveExprPtr,
// for_loop_associated_actions: std.ArrayList(AssociatedForLoop),
for_loop_scans: std.ArrayList(ForLoopScan),
action_scans: std.ArrayList(ActionScan),
declarations: std.ArrayList(Declaration),
head_rule_fields: std.ArrayList(HeadRuleField),

reporter: ?*Reporter,
migrator: *Migrator,
builtin_functions: *BuiltinFunctions,
rules: std.ArrayList(Namespaced(rule.Rule)),
templates: std.ArrayList(Namespaced(template.Template)),
functions: std.ArrayList(Namespaced(function.Function)),
imports: std.ArrayList(NamespacedImport),
tests: std.ArrayList(Namespaced(Test)),

pub const HeadRuleField = struct {
    head_rule: Namespaced(rule.Rule),
    variable: Variable,
};

pub const ValidationContext = enum {
    rule,
    template,
    query_test,
    function,
    function_test,

    fn toString(context: @This()) []const u8 {
        return switch (context) {
            .rule => "rule",
            .template => "template",
            .query_test => "query test",
            .function => "function",
            .function_test => "query test",
        };
    }
};

pub const Namespace = struct {
    abs_path: []const u8,
    rel_path: []const u8,
    src: []const u8,
    hash: u64,

    pub fn srcOnly(src: []const u8) @This() {
        return .{
            .abs_path = "/abs/path",
            .rel_path = "/rel/path",
            .src = src,
            .hash = 0,
        };
    }
};

pub fn Namespaced(comptime T: type) type {
    return struct {
        value: T,
        namespace: Namespace,
    };
}

pub const NamespacedImport = struct {
    value: import.Import,
    namespace: Namespace,
    import_namespace: Namespace,
};

pub const DeclarationVariant = union(enum) {
    import: import.Import,
    function: function.Function,
    rule: rule.Rule,
    template: template.Template,
    body_clause: rule.BodyClause,
};

pub const Declaration = struct {
    namespace: Namespace,
    qualified_hash: u64,
    name: []const u8,
    location: Location,
    variant: DeclarationVariant,
};

pub const LoopVarReference = struct {
    id: u64,
    field: u8,
};

pub const ForLoopBinding = union(enum) {
    static_value: ?BuiltinValue,
    for_loop_var: LoopVarReference,
    session: void,
    none: void,
};

pub const ForLoopField = struct {
    primary: bool,
    ty: BuiltinValueType,
    binding: ForLoopBinding,
};

pub const ForLoopFieldUsage = struct {
    field: u8,
};

pub const SortDirection = enum {
    descending,
    ascending,
};

pub const ForLoopBodyClause = struct {
    hash: u64,
    fields: []const u8,
};

pub const ForLoopSortField = struct {
    field: StaticOrLoopVar(u8),
    direction: StaticOrLoopVar(SortDirection),
};

pub fn StaticOrLoopVar(comptime T: type) type {
    return union(enum) {
        static_value: T,
        for_loop_var: LoopVarReference,
    };
}

pub const ForLoopPagination = struct {
    page_index: StaticOrLoopVar(u64),
    page_size: StaticOrLoopVar(u64),
};

pub const ForLoop = struct {
    for_loop: u64,
    sort: []const ForLoopSortField,
    pagination: ?ForLoopPagination,
    fields: []const ForLoopField,
    field_usages: []const ForLoopFieldUsage,
    body_clauses: []const ForLoopBodyClause,
};

// Instead of always comparing strings we enhance performance
// by storing all names as hashes to we can super-efficiently compare u64's
// instead of strings

pub const AssociatedAction = union(enum) {
    save_expr: *const expr.SaveExprPtr,
    // delete_expr: *const expr.DeleteExprPtr,
};

pub const AssociatedForLoop = struct {
    action: AssociatedAction,
    for_expr: *const expr.ForExprPtr,
};

pub const ActionScan = struct {
    action: AssociatedAction,
    rule_heads: std.ArrayList([]const u8),
};

pub const ForLoopScan = struct {
    for_expr: *const expr.ForExprPtr,
    rule_head: []const u8,
};

pub const IdInstanceScan = struct {
    name: []const u8,
    inside_save: ?*const expr.SaveExprPtr,
};

pub const BuiltinValueType = enum {
    boolean,
    session,
    id,
    string,
    int,
    float,
    void,
    html,
};

pub const BuiltinString = [builtin_string_len:0]u8;

pub fn builtinStringLen(input: anytype) usize {
    for (input, 0..) |val, index| {
        if (val == 0) {
            return index;
        }
    }
    return input.len - 1;
}

pub fn sepItemsToString(alloc: std.mem.Allocator, sep_items: []const Terminal(V.IDENTIFIER)) ![]const u8 {
    var str_items = std.ArrayList([]const u8).init(alloc);
    for (sep_items) |sep_item| {
        try str_items.append(sep_item.term_value.?);
    }

    return try std.mem.concat(alloc, u8, str_items.items);
}

pub const BuiltinValue = union(BuiltinValueType) {
    boolean: bool,
    session: u64,
    id: u64,
    string: BuiltinString,
    int: i64,
    float: f64,
    void: void,
    html: u64,

    pub fn lessThan(a: @This(), b: @This()) bool {
        if (@intFromEnum(a) != @intFromEnum(b)) {
            return false;
        } else {
            return switch (a) {
                .boolean => |boolean| boolean == false and b.boolean == true,
                .session => |session| session < b.session,
                .id => |id| id < b.id,
                .string => |string| std.mem.order(u8, &string, &b.string) == .lt,
                .int => |int| int < b.int,
                .float => |float| float < b.float,
                .void => false,
                .html => |inner_html| inner_html < b.html,
            };
        }
    }

    pub fn valueToString(self: @This(), allocator: std.mem.Allocator) ![]const u8 {
        switch (self) {
            .boolean => |value| return try std.fmt.allocPrint(allocator, "{}", .{value}),
            .session => |value| return try std.fmt.allocPrint(allocator, "Session<{}>", .{value}),
            .id => |value| return try std.fmt.allocPrint(allocator, "Id<{}>", .{value}),
            .string => |value| {
                const sentinel_index = std.mem.indexOfSentinel(u8, 0, &value);
                return try std.fmt.allocPrint(allocator, "{s}", .{value[0..sentinel_index]});
            },
            .int => |value| return try std.fmt.allocPrint(allocator, "{}", .{value}),
            .float => |value| return try std.fmt.allocPrint(allocator, "{}", .{value}),
            .void => return "void",
            .html => |value| return try std.fmt.allocPrint(allocator, "HTML<{}>", .{value}),
        }
    }

    pub fn valueToBuiltinString(self: @This()) !BuiltinString {
        var str: BuiltinString = undefined;
        @memset(&str, 0);

        switch (self) {
            .boolean => |value| _ = try std.fmt.bufPrint(&str, "{}", .{value}),
            .session => |value| _ = try std.fmt.bufPrint(&str, "Session<{}>", .{value}),
            .id => |value| _ = try std.fmt.bufPrint(&str, "Id<{}>", .{value}),
            .string => |value| {
                const sentinel_index = std.mem.indexOfSentinel(u8, 0, &value);
                _ = try std.fmt.bufPrint(&str, "{s}", .{value[0..sentinel_index]});
            },
            .int => |value| _ = try std.fmt.bufPrint(&str, "{}", .{value}),
            .float => |value| _ = try std.fmt.bufPrint(&str, "{}", .{value}),
            .void => str = copyIntoBuiltinString("void"),
            .html => |value| _ = try std.fmt.bufPrint(&str, "HTML<{}>", .{value}),
        }

        return str;
    }

    pub fn intlikesToInt(self: @This()) @This() {
        return switch (self) {
            .session => |value| .{ .int = @intCast(value) },
            .id => |value| .{ .int = @intCast(value) },
            .html => |value| .{ .int = @intCast(value) },
            else => self,
        };
    }

    pub fn hash(self: @This()) u64 {
        var hasher = std.hash.XxHash3.init(@intFromEnum(self));

        switch (self) {
            .boolean => |value| hasher.update(&std.mem.toBytes(value)),
            .session => |value| hasher.update(&std.mem.toBytes(value)),
            .id => |value| hasher.update(&std.mem.toBytes(value)),
            .string => |value| hasher.update(&std.mem.toBytes(value)),
            .int => |value| hasher.update(&std.mem.toBytes(value)),
            .float => |value| hasher.update(&std.mem.toBytes(value)),
            .void => {},
            .html => |value| hasher.update(&std.mem.toBytes(value)),
        }

        return hasher.final();
    }
};

pub const Hash = struct {
    hash_out: u32,
    // original: []const u8,
};

pub const BodyClause = struct {
    name: Hash,
    fields: std.ArrayList(BodyField),
};

pub const BodyField = struct {
    primary_key: bool,
    field: Hash,
    ty: u8,
};

pub const HashedRule = struct {
    head_name: Namespaced([]const u8),
    head_name_hash: Hash,
    head_attributes: [][]const u8,
    head_attribute_hashes: []Hash,
    body_clauses: [][]const u8,
    body_clause_hashes: []Hash,
};

pub const Type = union(enum) {
    builtin: BuiltinValueType,
    item: ItemType,
};

pub const ItemType = struct {
    name: []const u8,
    location: Location,
    namespace: Namespace,
    import: ?[]const u8,
};

pub const NameAndLocation = struct {
    name: []const u8,
    location: Location,
};

const Variable = struct {
    name: Terminal(V.IDENTIFIER),
    ty: Type,
    mutable: bool = false,
};

// Values that can be cast to integers

fn intLike(ty: Type) bool {
    switch (ty) {
        .builtin => |builtin| {
            switch (builtin) {
                .int, .id, .session => return true,
                else => return false,
            }
        },
        else => {
            return false;
        },
    }
}

pub fn compareTypes(ty0: Type, ty1: Type) bool {
    if (@intFromEnum(ty0) != @intFromEnum(ty1)) {
        return false;
    } else {
        switch (ty0) {
            .builtin => |builtin| {
                return std.meta.eql(builtin, ty1.builtin);
            },
            .item => |item| {
                return std.mem.eql(u8, item.name, ty1.item.name) and std.mem.eql(u8, item.namespace.abs_path, ty1.item.namespace.abs_path);
            },
        }
    }
}

pub fn copyIntoBuiltinString(str: []const u8) BuiltinString {
    var buffer: [builtin_string_len:0]u8 = undefined;
    for (0..builtin_string_len) |index| {
        if (index == str.len) {
            buffer[index] = 0;
            break;
        }
        buffer[index] = str[index];
    }
    buffer[builtin_string_len - 1] = 0;
    return buffer;
}

pub fn builtinStringToSlice(buffer: [builtin_string_len]u8) []const u8 {
    return std.mem.sliceTo(@as([]const u8, @ptrCast(&buffer)), 0);
}

pub fn emptyBuiltinString() BuiltinString {
    var new_builtin_string: BuiltinString = undefined;
    new_builtin_string[0] = 0;
    return new_builtin_string;
}

pub fn hash(src: []const u8) Hash {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    sip_hash.update(src);
    const hash_out: u32 = @truncate(sip_hash.finalInt());
    return Hash{
        .hash_out = hash_out,
        // .original = src,
    };
}

// pub fn initHashedRules(allocator: std.mem.Allocator, rules: std.ArrayList(rule.Rule)) !std.ArrayList(HashedRule) {
//     var hashed_rules = std.ArrayList(HashedRule).init(allocator);

//     for (rules.items) |inner_rule| {
//         const head = inner_rule.head;
//         const name = head.name;

//         const head_name_hash = hash(name.term_value.?);

//         var head_attribute_hashes = std.ArrayList(Hash).init(allocator);
//         var head_attributes = std.ArrayList([]const u8).init(allocator);
//         for (head.attributes.sep_items) |attribute| {
//             const attribute_name = attribute.term_value.?;
//             const attribute_name_hash = hash(attribute_name);
//             try head_attribute_hashes.append(attribute_name_hash);
//             try head_attributes.append(attribute_name);
//         }

//         var body_clause_hashes = std.ArrayList(Hash).init(allocator);
//         var body_clauses = std.ArrayList([]const u8).init(allocator);
//         for (inner_rule.body.sep_items) |body_clause| {
//             const body_clause_name = body_clause.name.term_value.?;
//             const body_clause_name_hash = hash(body_clause_name);
//             try body_clause_hashes.append(body_clause_name_hash);
//             try body_clauses.append(body_clause_name);
//         }

//         try hashed_rules.append(.{
//             .head_name_hash = head_name_hash,
//             .head_name = name.term_value.?,
//             .head_attribute_hashes = head_attribute_hashes.items,
//             .head_attributes = head_attributes.items,
//             .body_clause_hashes = body_clause_hashes.items,
//             .body_clauses = body_clauses.items,
//         });
//     }

//     return hashed_rules;
// }

pub fn initBodyClauses(allocator: std.mem.Allocator, rules: std.ArrayList(Namespaced(rule.Rule))) !std.ArrayList(BodyClause) {
    _ = rules;

    const body_clauses = std.ArrayList(BodyClause).init(allocator);

    // for (rules.items) |inner_rule| {
    //     for (inner_rule.body.sep_items) |body_item| {
    //         var body_fields = std.ArrayList(BodyField).init(allocator);
    //         const name_hash = hash(body_item.name.term_value.?);
    //         for (body_item.attributes.sep_items) |var_or_literal| {
    //             switch (var_or_literal) {
    //                 .literal => {},
    //                 .variable => |attribute| {
    //                     var primary_key = false;
    //                     const field_hash = hash(attribute.name.term_value.?);
    //                     switch (attribute.primary_key) {
    //                         .some => {
    //                             primary_key = true;
    //                         },
    //                         else => {},
    //                     }

    //                     var ty: u8 = 0;
    //                     const ty_str = attribute.ty.term_value.?;
    //                     if (std.mem.eql(u8, "Session", ty_str)) {
    //                         ty = 0;
    //                     } else if (std.mem.eql(u8, "Id", ty_str)) {
    //                         ty = 1;
    //                     } else if (std.mem.eql(u8, "String", ty_str)) {
    //                         ty = 2;
    //                     }

    //                     try body_fields.append(.{ .primary_key = primary_key, .field = field_hash, .ty = ty });
    //                 },
    //             }
    //         }

    //         try body_clauses.append(.{ .name = name_hash, .fields = body_fields });
    //     }
    // }

    return body_clauses;
}

pub fn literalToString(allocator: std.mem.Allocator, literal: expr.LiteralValue) ![]const u8 {
    switch (literal) {
        .boolean => |boolean| {
            switch (boolean) {
                .value_true => return "true",
                .value_false => return "false",
            }
        },
        .string => |string| {
            return try std.fmt.allocPrint(allocator, "\"{s}\"", .{string.term_value.?});
        },
        .int => |int| {
            return int.term_value.?;
        },
        .float => |float| {
            return float.term_value.?;
        },
    }
}

pub fn literalExprToBuiltin(literal: expr.LiteralValue) !BuiltinValue {
    switch (literal) {
        .string => |string| {
            return .{ .string = Preprocessor.copyIntoBuiltinString(string.term_value.?) };
        },
        .int => |int| {
            return .{ .int = try std.fmt.parseInt(i64, int.term_value.?, 10) };
        },
        .float => |float| {
            return .{ .float = try std.fmt.parseFloat(f64, float.term_value.?) };
        },
        .boolean => |boolean| {
            switch (boolean) {
                .value_false => return .{ .boolean = false },
                .value_true => return .{ .boolean = true },
            }
        },
    }
}

pub const BodyFieldVariable = struct {
    primary_key: ?Terminal(V.AT),
    name: Terminal(V.IDENTIFIER),
    ty: Terminal(V.IDENTIFIER),
    rule_attribute_index: ?usize,
};

pub const BodyFieldVariant = union(enum) {
    variable: BodyFieldVariable,
    value: expr.Value,
};

const CheckBodyField = struct {
    rule: Terminal(V.IDENTIFIER),
    rule_hash: Hash,
    clause_name: expr.NamespacedIdentifier,
    clause_hash: Hash,
    attribute_index: usize,
    attribute_len: usize,
    variant: BodyFieldVariant,
    namespace: Namespace,

    fn location(self: @This()) Location {
        switch (self.variant) {
            .value => |value| return calcValueLocation(value),
            .variable => |variable| return variable.name.location,
        }
    }

    fn getPrimaryKey(self: @This()) ?Terminal(V.AT) {
        switch (self.variant) {
            .value => return null,
            .variable => |variable| {
                if (variable.primary_key) |primary_key| {
                    return primary_key;
                } else {
                    return null;
                }
            },
        }
    }

    fn getVariable(self: @This()) ?BodyFieldVariable {
        switch (self.variant) {
            .value => return null,
            .variable => |variable| return variable,
        }
    }

    fn sameVariableName(self: @This(), other: @This()) bool {
        if (self.getVariable()) |variable| {
            if (other.getVariable()) |inner_variable| {
                return std.mem.eql(u8, variable.name.term_value.?, inner_variable.name.term_value.?);
            }
        }
        return false;
    }
};

fn validateBodyFieldVariantType(self: *Preprocessor, namespace: Namespace, variant: BodyFieldVariant) !Type {
    switch (variant) {
        .value => |value| return try self.validateValue(namespace, value, &.{}, .rule),
        .variable => |variable| {
            return try self.validateTypeIdentifier(namespace, variable.ty);
        },
    }
}

fn hashSeparated(separated: Parser.Separated(.DOT, Parser.Terminal(.IDENTIFIER))) Hash {
    const key = [_]u8{0} ** 16;
    var sip_hash = std.hash.SipHash64(4, 8).init(&key);
    for (separated.sep_items) |sep_item| {
        sip_hash.update(sep_item.term_value.?);
    }

    const hash_out: u32 = @truncate(sip_hash.finalInt());
    return Hash{
        .hash_out = hash_out,
        // .original = src,
    };
}

fn initCheckBodyFields(self: *Preprocessor, rules: std.ArrayList(Namespaced(Syntax.Rule))) !std.ArrayList(CheckBodyField) {
    var check_body_fields = std.ArrayList(CheckBodyField).init(self.allocator);

    for (rules.items) |namespaced_rule| {
        const inner_rule = namespaced_rule.value;
        for (inner_rule.body.sep_items) |body_item| {

            // check that the body item exists in another file if its an import
            const resolved_ident = try self.resolvedIdent(namespaced_rule.namespace, body_item.namespaced_ident);
            if (resolved_ident.importer_namespace.hash != resolved_ident.resolved_namespace.hash) {
                var found_import = false;
                for (self.declarations.items) |declaration| {
                    if (declaration.namespace.hash == resolved_ident.resolved_namespace.hash) {
                        switch (declaration.variant) {
                            .body_clause => |body_clause| {
                                const items = body_clause.namespaced_ident.sep_items;
                                if (items.len == 1 and std.mem.eql(u8, items[0].term_value.?, resolved_ident.ident.name)) {
                                    found_import = true;
                                    break;
                                }
                            },
                            else => {},
                        }
                    }
                }

                if (!found_import) {
                    if (self.reporter) |reporter| {
                        const items = body_item.namespaced_ident.sep_items;
                        try reporter.preprocessorInvalidBodyClauseImport(namespaced_rule.namespace, items[1], items[0]);
                    }
                    return error.PreprocessorInvalidBodyClauseImport;
                }
            }

            for (body_item.attributes.sep_items, 0..) |var_or_literal, attribute_index| {
                switch (var_or_literal) {
                    .value => |value| {
                        try check_body_fields.append(.{
                            .rule = inner_rule.head.name,
                            .rule_hash = hash(inner_rule.head.name.term_value.?),
                            .clause_name = body_item.namespaced_ident,
                            .clause_hash = hashSeparated(body_item.namespaced_ident),
                            .attribute_index = attribute_index,
                            .attribute_len = body_item.attributes.sep_items.len,
                            .variant = .{
                                .value = value,
                            },
                            .namespace = namespaced_rule.namespace,
                        });
                    },
                    .variable => |attribute| {
                        var rule_attribute_index: ?usize = null;
                        for (inner_rule.head.attributes.sep_items, 0..) |rule_attribute, index| {
                            const name = outer: {
                                switch (rule_attribute) {
                                    .reduce => |reduce| break :outer reduce.name.term_value.?,
                                    .value => |value| break :outer value.name.term_value.?,
                                    .body_property => |body_property| break :outer body_property.term_value.?,
                                }
                            };

                            if (std.mem.eql(u8, attribute.name.term_value.?, name)) {
                                rule_attribute_index = index;
                            }
                        }

                        var primary_key: ?Terminal(V.AT) = null;
                        switch (attribute.primary_key) {
                            .some => |inner_primary_key| {
                                primary_key = inner_primary_key;
                            },
                            else => {},
                        }

                        try check_body_fields.append(.{
                            .rule = inner_rule.head.name,
                            .rule_hash = hash(inner_rule.head.name.term_value.?),
                            .clause_name = body_item.namespaced_ident,
                            .clause_hash = hashSeparated(body_item.namespaced_ident),
                            .attribute_index = attribute_index,
                            .attribute_len = body_item.attributes.sep_items.len,
                            .variant = .{
                                .variable = .{
                                    .primary_key = primary_key,
                                    .name = attribute.name,
                                    .ty = attribute.ty,
                                    .rule_attribute_index = rule_attribute_index,
                                },
                            },
                            .namespace = namespaced_rule.namespace,
                        });
                    },
                }
            }
        }
    }

    return check_body_fields;
}

// A type can be either String, Id, Session, HTML or <RuleHeadName>.Item

fn validateType(self: *Preprocessor, namespace: Namespace, ty: expr.Property) !Type {
    if (ty.sep_items.len == 1) {
        const term_value = ty.sep_items[0].term_value.?;

        if (std.mem.eql(u8, term_value, "String")) {
            return .{ .builtin = .string };
        } else if (std.mem.eql(u8, term_value, "Void")) {
            return .{ .builtin = .void };
        } else if (std.mem.eql(u8, term_value, "Session")) {
            return .{ .builtin = .session };
        } else if (std.mem.eql(u8, term_value, "Bool")) {
            return .{ .builtin = .boolean };
        } else if (std.mem.eql(u8, term_value, "Id")) {
            return .{ .builtin = .id };
        } else if (std.mem.eql(u8, term_value, "HTML")) {
            return .{ .builtin = .html };
        } else if (std.mem.eql(u8, term_value, "Int")) {
            return .{ .builtin = .int };
        } else if (std.mem.eql(u8, term_value, "Float")) {
            return .{ .builtin = .float };
        } else {
            if (self.reporter) |reporter| {
                try reporter.preprocessorInvalidType(namespace, ty.sep_items[0].location);
            }
            return error.PreprocessorInvalidType;
        }
    // } else if (ty.sep_items.len >= 2 and ty.sep_items.len <= 3 and std.mem.eql(u8, ty.sep_items[ty.sep_items.len - 1].term_value.?, "Item")) {
    //     const sep_items: []const Terminal(V.IDENTIFIER) = ty.sep_items[0 .. ty.sep_items.len - 1];
    //     const namespaced_rule = try self.namespacedIdentifierMatchesDeclaration(rule.Rule, namespace, .{ .sep_items = @constCast(sep_items) });

    //     var term_index: usize = 0;
    //     var inner_import: ?[]const u8 = null;
    //     if (ty.sep_items.len == 3) {
    //         term_index = 1;
    //         inner_import = ty.sep_items[0].term_value.?;
    //     }

    //     const term_value = ty.sep_items[term_index].term_value.?;
    //     const term_location = ty.sep_items[term_index].location;

    //     return .{
    //         .item = .{ .name = term_value, .location = term_location, .namespace = namespaced_rule.namespace, .import = inner_import },
    //     };
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidType(namespace, Location.range(ty.sep_items[0].location, ty.sep_items[ty.sep_items.len - 1].location));
        }
        return error.PreprocessorInvalidType;
    }
}

pub const OpNameAndLocation = struct {
    name: []const u8,
    location: Location,
    boolean: bool = false,
};

pub fn mathOpNameAndLocation(outer_op: expr.Operation) OpNameAndLocation {
    switch (outer_op) {
        .not_equals => |op| return .{ .name = "not equals", .location = op.location, .boolean = true },
        .double_equals => |op| return .{ .name = "equals", .location = op.location, .boolean = true },
        .less_than => |op| return .{ .name = "less than", .location = op.location, .boolean = true },
        .less_than_or_eq => |op| return .{ .name = "less than or equal", .location = op.location, .boolean = true },
        .greater_than => |op| return .{ .name = "greater than", .location = op.location, .boolean = true },
        .greater_than_or_eq => |op| return .{ .name = "greater than or equal", .location = op.location, .boolean = true },

        .add => |op| return .{ .name = "add", .location = op.location },
        .divide => |op| return .{ .name = "divide", .location = op.location },
        .multiply => |op| return .{ .name = "multiply", .location = op.location },
        .subtract => |op| return .{ .name = "subtract", .location = op.location },
        .modulus => |op| return .{ .name = "modulus", .location = op.location },
    }
}

fn literalType(literal: expr.LiteralValue) Type {
    switch (literal) {
        .boolean => {
            return .{ .builtin = .boolean };
        },
        .int => {
            return .{ .builtin = .int };
        },
        .string => {
            return .{ .builtin = .string };
        },
        .float => {
            return .{ .builtin = .float };
        },
    }
}

fn literalLocation(literal: expr.LiteralValue) Location {
    switch (literal) {
        .boolean => |boolean| {
            switch (boolean) {
                .value_true => |value_true| return value_true.location,
                .value_false => |value_false| return value_false.location,
            }
        },
        .int => |int| {
            return int.location;
        },
        .string => |string| {
            return string.location;
        },
        .float => |float| {
            return float.location;
        },
    }
}

fn validateBuiltinFunction(self: *Preprocessor, namespace: Namespace, inner_function: Terminal(V.IDENTIFIER), function_called_with: []const expr.Value, called_with_tys: []const Type, validation_context: ValidationContext) !Type {
    if (self.builtin_functions.functionWithName(inner_function.term_value.?)) |builtin_function| {
        if (builtin_function.expect and validation_context != .function_test) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorBuiltinExpectOutsideTest(namespace, inner_function.location);
            }
            return error.PreprocessorBuiltinWrongArity;
        } else if (function_called_with.len != builtin_function.arg_tys.len) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorBuiltinWrongArity(namespace, inner_function, builtin_function.arg_tys.len, function_called_with.len);
            }
            return error.PreprocessorBuiltinWrongArity;
        } else {
            for (function_called_with, called_with_tys, builtin_function.arg_tys) |called_with, called_with_ty, builtin_arg_ty| {
                const arg_ty = .{ .builtin = builtin_arg_ty };
                const arg_str = try typeToString(self.allocator, arg_ty);
                const called_with_str = try typeToString(self.allocator, called_with_ty);

                if (!compareTypes(arg_ty, called_with_ty)) {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorBuiltinWrongArgType(namespace, arg_str, called_with_str, calcValueLocation(called_with));
                    }
                    return error.PreprocessorBuiltinWrongArgType;
                }
            }

            return .{ .builtin = builtin_function.return_ty };
        }
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidBuiltin(namespace, inner_function);
        }
        return error.PreprocessorInvalidBuiltin;
    }
}

fn validateValue(self: *Preprocessor, namespace: Namespace, value: expr.Value, variables: []const Variable, validation_context: ValidationContext) !Type {
    switch (value) {
        .not => |not_value| {
            const ty = try self.validateValue(namespace, not_value.value.*, variables, validation_context);

            if (!compareTypes(ty, .{ .builtin = .boolean })) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorNonBooleanNot(namespace, calcValueLocation(not_value.value.*));
                }
                return error.PreprocessorNonBooleanNot;
            }
        },
        .math_op => |outer_math_op| {
            const math_op = outer_math_op.anti_loop_inner;

            const left_value = rethere: {
                switch (math_op.left) {
                    .braces => |inner| break :rethere inner.value,
                    .no_braces => |inner| break :rethere inner,
                }
            };
            const right_value = rethere: {
                switch (math_op.right) {
                    .braces => |inner| break :rethere inner.value,
                    .no_braces => |inner| break :rethere inner,
                }
            };

            const left_ty = try self.validateValue(namespace, left_value, variables, validation_context);
            const right_ty = try self.validateValue(namespace, right_value, variables, validation_context);
            const left_ty_name = try typeToString(self.allocator, left_ty);
            const right_ty_name = try typeToString(self.allocator, right_ty);
            const math_op_name_and_location = mathOpNameAndLocation(math_op.op);

            if (compareTypes(left_ty, right_ty)) {
                if (compareTypes(left_ty, .{ .builtin = .int }) or compareTypes(left_ty, .{ .builtin = .float })) {
                    if (math_op_name_and_location.boolean) {
                        return .{ .builtin = .boolean };
                    } else {
                        return left_ty;
                    }
                } else {
                    switch (math_op.op) {
                        .add => {
                            if (compareTypes(left_ty, .{ .builtin = .string })) {
                                return left_ty;
                            }
                        },
                        else => {},
                    }
                }
            }
            if (self.reporter) |reporter| {
                try reporter.preprocessorUnsupportedMathOp(namespace, math_op_name_and_location.name, left_ty_name, right_ty_name, math_op_name_and_location.location);
            }
            return error.PreprocessorUnsupportedMathOp;
        },
        .literal => |literal| {
            return literalType(literal);
        },
        .id_instance => |id_instance| {
            switch (validation_context) {
                .rule, .function, .function_test => {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorValueDoesNotFitContext(namespace, "id instance", validation_context.toString(), calcValueLocation(value));
                    }
                    return error.PreprocessorValueDoesNotFitContext;
                },
                .template, .query_test => {
                    try self.id_instances.append(.{ .name = id_instance.term_value.?, .inside_save = self.inside_save });
                    return .{ .builtin = .id };
                },
            }
        },
        .prop_or_call => |prop_or_call| {
            const items = prop_or_call.property.sep_items;

            if (items.len == 1 and std.mem.eql(u8, items[0].term_value.?, "void")) {
                return .{ .builtin = .void };
            }

            if (items.len > 2) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorMaxOneProperty(namespace, Location.range(items[0].location, items[items.len - 1].location));
                }
                return error.PreprocessorMaxOneProperty;
            }

            if (optToOpt(prop_or_call.call_w_braces)) |call_w_braces| {
                var function_called_with: []const expr.Value = &.{};
                var called_with_tys = std.ArrayList(Type).init(self.allocator);

                if (optToOpt(call_w_braces.call)) |args| {
                    function_called_with = args.sep_items;
                    for (function_called_with) |called_with| {
                        try called_with_tys.append(try self.validateValue(namespace, called_with, variables, validation_context));
                    }
                }

                if (items.len == 2 and std.mem.eql(u8, items[0].term_value.?, "bi")) {
                    return try self.validateBuiltinFunction(namespace, items[1], function_called_with, called_with_tys.items, validation_context);
                } else {
                    const namespaced_inner_function = try self.namespacedIdentifierMatchesDeclaration(function.Function, namespace, prop_or_call.property);
                    const inner_function = namespaced_inner_function.value;

                    var function_args: []const function.FunctionArg = &.{};

                    if (optToOpt(inner_function.args)) |args| {
                        function_args = args.sep_items;
                    }

                    if (function_called_with.len != function_args.len) {
                        if (self.reporter) |reporter| {
                            const func_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, prop_or_call.property);
                            try reporter.preprocessorWrongArity(namespace, namespaced_inner_function.namespace, func_name_and_location, inner_function.name, function_args.len, function_called_with.len);
                        }
                        return error.PreprocessorWrongArity;
                    } else {
                        for (function_called_with, function_args) |called_with, arg| {
                            const arg_ty = try self.validateTypeIdentifier(namespace, arg.ty);
                            const called_with_ty = try self.validateValue(namespace, called_with, variables, validation_context);

                            const arg_str = try typeToString(self.allocator, arg_ty);
                            const called_with_str = try typeToString(self.allocator, called_with_ty);

                            if (!compareTypes(arg_ty, called_with_ty)) {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorWrongArgType(namespace, namespaced_inner_function.namespace, arg_str, called_with_str, calcValueLocation(called_with), Location.range(arg.name.location, arg.ty.location));
                                }
                                return error.PreprocessorWrongArgType;
                            }
                        }
                    }

                    return try self.validateTypeIdentifier(namespace, inner_function.return_type);
                }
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
                            const outer_ty = inner_found_variable_ty;
                            const base = items[0];
                            const property = items[1];

                            switch (outer_ty) {
                                .builtin => {
                                    if (self.reporter) |reporter| {
                                        try reporter.preprocessorInvalidPropType(namespace, try typeToString(self.allocator, outer_ty), base.location);
                                    }
                                    return error.PreprocessorInvalidPropType;
                                },
                                .item => |inner_item| {
                                    const name_ident = .{
                                        .variant = V.IDENTIFIER,
                                        .term_value = inner_item.name,
                                    };
                                    const sep_items: []Terminal(V.IDENTIFIER) = try self.allocator.dupe(Terminal(V.IDENTIFIER), &.{name_ident});
                                    const inner_property: expr.Property = .{ .sep_items = sep_items };
                                    const namespaced_rule = try self.namespacedIdentifierMatchesDeclaration(rule.Rule, inner_item.namespace, inner_property);

                                    var valid_ty_exists = false;
                                    var valid_attribute_names = std.StringHashMap(void).init(self.allocator);

                                    var inner_variables = std.ArrayList(Variable).init(self.allocator);

                                    for (self.head_rule_fields.items) |*head_rule_field| {
                                        if (namespaced_rule.namespace.hash == namespaced_rule.namespace.hash and
                                            std.mem.eql(u8, head_rule_field.head_rule.value.head.name.term_value.?, namespaced_rule.value.head.name.term_value.?))
                                        {
                                            try inner_variables.append(head_rule_field.variable);
                                        }
                                    }

                                    for (namespaced_rule.value.head.attributes.sep_items) |head_attribute| {
                                        switch (head_attribute) {
                                            .value => |head_attribute_value| {
                                                try valid_attribute_names.put(head_attribute_value.name.term_value.?, {});
                                                if (std.mem.eql(u8, head_attribute_value.name.term_value.?, property.term_value.?)) {
                                                    return try self.validateValue(inner_item.namespace, head_attribute_value.value, inner_variables.items, .rule);
                                                }
                                            },
                                            else => {},
                                        }
                                    }

                                    // body_attributes

                                    for (self.check_body_fields.items) |check_body_field| {
                                        if (check_body_field.namespace.hash == inner_item.namespace.hash and
                                            std.mem.eql(u8, inner_item.name, check_body_field.rule.term_value.?))
                                        {
                                            valid_ty_exists = true;
                                            switch (check_body_field.variant) {
                                                .variable => |variable| {
                                                    try valid_attribute_names.put(variable.name.term_value.?, {});

                                                    if (std.mem.eql(u8, property.term_value.?, variable.name.term_value.?)) {
                                                        return try self.validateTypeIdentifier(namespace, variable.ty);
                                                    }
                                                },
                                                .value => {
                                                    // do nothing
                                                },
                                            }
                                        }
                                    }

                                    if (valid_ty_exists) {
                                        if (self.reporter) |reporter| {
                                            var ty_str = try typeToString(self.allocator, outer_ty);
                                            if (inner_item.import) |inner_import_name| {
                                                ty_str = try std.mem.concat(self.allocator, u8, &.{ inner_import_name, ".", ty_str });
                                            }
                                            try reporter.preprocessorInvalidQueryPropType(namespace, ty_str, property.term_value.?, try stringHashMapToSlice(self.allocator, valid_attribute_names), property.location);
                                        }
                                        return error.PreprocessorInvalidQueryPropType;
                                    } else {
                                        // We should not be given invalid types
                                        std.debug.print("internal error - validateDotProperty recieved invalid type\n", .{});
                                        return error.PreprocessorInvalidExistingType;
                                    }
                                    // if (self.reporter) |reporter| {
                                    //     try reporter.preprocessorInvalidQueryPropType(query_type.rule_name, base.location);
                                    // }
                                    // return error.PreprocessorInvalidQueryPropType;
                                },
                            }
                        }
                        return inner_found_variable_ty;
                    } else {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorUndeclaredSingleVar(namespace, calcValueLocation(value));
                        }
                        return error.PreprocessorUndeclaredSingleVar;
                    }
                }
            }
        },
    }

    unreachable;
}

fn terminalToValue(allocator: std.mem.Allocator, terminal: Terminal(V.IDENTIFIER)) !expr.Value {
    const sep_items: []const Terminal(V.IDENTIFIER) = try allocator.dupe(Terminal(V.IDENTIFIER), &.{terminal});
    const property: expr.Property = .{ .sep_items = @constCast(sep_items) };
    return .{ .prop_or_call = .{ .property = property, .call_w_braces = .none } };
}

fn stringHashMapToSlice(allocator: std.mem.Allocator, hash_map: std.StringHashMap(void)) ![]const []const u8 {
    var array_list = std.ArrayList([]const u8).init(allocator);
    var iter = hash_map.keyIterator();
    while (iter.next()) |item| {
        try array_list.append(item.*);
    }
    return array_list.items;
}

pub fn calcValueLocation(value: expr.Value) Location {
    switch (value) {
        .not => |not_value| {
            return calcValueLocation(not_value.value.*);
        },
        .math_op => |outer_math_op| {
            const math_op = outer_math_op.anti_loop_inner;

            const left_value = rethere: {
                switch (math_op.left) {
                    .braces => |inner| break :rethere inner.value,
                    .no_braces => |inner| break :rethere inner,
                }
            };
            const right_value = rethere: {
                switch (math_op.right) {
                    .braces => |inner| break :rethere inner.value,
                    .no_braces => |inner| break :rethere inner,
                }
            };

            return Location.range(calcValueLocation(left_value), calcValueLocation(right_value));
        },
        .literal => |literal| {
            switch (literal) {
                .boolean => |boolean| {
                    switch (boolean) {
                        .value_true => |inner_value| return inner_value.location,
                        .value_false => |inner_value| return inner_value.location,
                    }
                },
                .int => |int| {
                    return int.location;
                },
                .string => |string| {
                    return string.location;
                },
                .float => |float| {
                    return float.location;
                },
            }
        },
        .id_instance => |id_instance| {
            return id_instance.location;
        },
        .prop_or_call => |prop_or_call| {
            const start = prop_or_call.property.sep_items[0].location;
            var end = prop_or_call.property.sep_items[prop_or_call.property.sep_items.len - 1].location;

            switch (prop_or_call.call_w_braces) {
                .some => |call_w_braces| {
                    end = call_w_braces._1.location;
                },
                .none => {},
            }

            return Location.range(start, end);
        },
    }
}

fn builtinTypeToString(builtin: BuiltinValueType) []const u8 {
    return switch (builtin) {
        .boolean => "Bool",
        .void => "Void",
        .html => "HTML",
        .id => "Id",
        .session => "Session",
        .string => "String",
        .int => "Int",
        .float => "Float",
    };
}

pub fn typeToString(allocator: std.mem.Allocator, ty: Type) ![]const u8 {
    switch (ty) {
        .builtin => |builtin| {
            return builtinTypeToString(builtin);
        },
        .item => |item| {
            return try std.mem.concat(allocator, u8, &.{ item.name, ".Item" });
        },
    }

    unreachable;
}

fn declarationVariantToString(variant: DeclarationVariant) []const u8 {
    return switch (variant) {
        .body_clause => "body clause",
        .function => "function",
        .import => "import",
        .rule => "rule head",
        .template => "template",
    };
}

pub fn namespacedIdentifierMatchesDeclaration(self: *Preprocessor, comptime T: type, namespace: Namespace, namespaced_ident: expr.NamespacedIdentifier) !Namespaced(T) {
    const items = namespaced_ident.sep_items;
    var decl_within_namespace = items[0];

    if (items.len > 2) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorMaxOneProperty(namespace, Location.range(items[0].location, items[items.len - 1].location));
        }
        return error.PreprocessorMaxOneProperty;
    } else if (items.len == 2) {
        decl_within_namespace = items[1];
    }

    const prev_namespace = namespace;
    var inner_namespace = prev_namespace;

    if (items.len == 2) {
        var found_import = false;
        for (self.imports.items) |inner_import| {
            if (std.mem.eql(u8, items[0].term_value.?, inner_import.value.name.term_value.?)) {
                inner_namespace = inner_import.import_namespace;
                found_import = true;
                break;
            }
        }
        if (!found_import) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorImportMissing(prev_namespace, items[0].term_value.?, items[0].location);
            }
            return error.PreprocessorImportMissing;
        }
    }

    var declaration_ty_str: []const u8 = "";
    if (comptime T == rule.Rule) {
        declaration_ty_str = "rule head";
    } else if (comptime T == function.Function) {
        declaration_ty_str = "function";
    } else if (comptime T == template.Template) {
        declaration_ty_str = "template";
    } else if (comptime T == rule.BodyClause) {
        declaration_ty_str = "body clause";
    } else {
        @compileError("String conversion not defined for declaration type");
    }

    var wrong_ty: ?[]const u8 = null;

    for (self.declarations.items) |declaration| {
        const inner_wrong_ty = declarationVariantToString(declaration.variant);
        if (declaration.namespace.hash == inner_namespace.hash) {
            switch (declaration.variant) {
                .rule => |inner_rule| {
                    if (std.mem.eql(u8, inner_rule.head.name.term_value.?, decl_within_namespace.term_value.?)) {
                        if (comptime T == rule.Rule) {
                            return .{ .value = inner_rule, .namespace = inner_namespace };
                        } else {
                            wrong_ty = inner_wrong_ty;
                        }
                    }
                },
                .function => |inner_function| {
                    if (std.mem.eql(u8, inner_function.name.term_value.?, decl_within_namespace.term_value.?)) {
                        if (comptime T == function.Function) {
                            return .{ .value = inner_function, .namespace = inner_namespace };
                        } else {
                            wrong_ty = inner_wrong_ty;
                        }
                    }
                },
                .template => |inner_template| {
                    if (std.mem.eql(u8, inner_template.name.term_value.?, decl_within_namespace.term_value.?)) {
                        if (comptime T == template.Template) {
                            return .{ .value = inner_template, .namespace = inner_namespace };
                        } else {
                            wrong_ty = inner_wrong_ty;
                        }
                    }
                },
                .import => |inner_import| {
                    if (std.mem.eql(u8, inner_import.name.term_value.?, decl_within_namespace.term_value.?)) {
                        if (comptime T == import.Import) {
                            return .{ .value = inner_import, .namespace = inner_namespace };
                        } else {
                            wrong_ty = inner_wrong_ty;
                        }
                    }
                },
                .body_clause => |inner_body_clause| {
                    if (std.mem.eql(u8, declaration.name, decl_within_namespace.term_value.?)) {
                        if (comptime T == rule.BodyClause) {
                            return .{ .value = inner_body_clause, .namespace = inner_namespace };
                        } else {
                            wrong_ty = inner_wrong_ty;
                        }
                    }
                },
            }
        }
    }

    if (wrong_ty) |inner_wrong_ty| {
        if (self.reporter) |reporter| {
            try reporter.preprocessorWrongDeclarationType(namespace, declaration_ty_str, inner_wrong_ty, decl_within_namespace);
        }
        return error.PreprocessorWrongDeclarationType;
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidDeclarationName(namespace, declaration_ty_str, decl_within_namespace, inner_namespace.rel_path);
        }
        return error.PreprocessorInvalidDeclarationName;
    }
}

pub fn termToNameAndLocation(term: Terminal(V.IDENTIFIER)) NameAndLocation {
    return .{
        .name = term.term_value.?,
        .location = term.location,
    };
}

pub fn namespacedIdentifierToNameAndLocation(allocator: std.mem.Allocator, namespaced_ident: expr.NamespacedIdentifier) !NameAndLocation {
    var list = std.ArrayList([]const u8).init(allocator);
    const items = namespaced_ident.sep_items;
    var location = items[0].location;
    if (items.len > 1) {
        location = Location.range(items[0].location, items[items.len - 1].location);
    }

    for (items) |terminal| {
        try list.append(terminal.term_value.?);
    }

    const name = try std.mem.join(allocator, ".", list.items);
    return .{
        .name = name,
        .location = location,
    };
}

fn validateQuery(self: *Preprocessor, namespace: Namespace, query: expr.Query, variables: []const Variable) !Type {
    const valid_namespaced_rule = try self.namespacedIdentifierMatchesDeclaration(rule.Rule, namespace, query.namespaced_head_clause_name);
    const valid_head_clause = valid_namespaced_rule.value.head.name.term_value.?;
    const query_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, query.namespaced_head_clause_name);

    if (optToOpt(query.query_vals)) |query_vals| {
        for (query_vals.sep_items) |query_val| {
            const field_name = query_val.name;
            var field_ty: ?Type = null;
            var field_ty_location: ?Location = null;

            var actual_attribute_type: ?[]const u8 = null;

            var valid_attributes = std.StringHashMap(void).init(self.allocator);
            for (self.check_body_fields.items) |check_body_field| {
                if (check_body_field.namespace.hash == valid_namespaced_rule.namespace.hash and
                    std.mem.eql(u8, check_body_field.rule.term_value.?, valid_head_clause))
                {
                    if (check_body_field.getVariable()) |variable| {
                        try valid_attributes.put(variable.name.term_value.?, {});

                        if (std.mem.eql(u8, variable.name.term_value.?, field_name.term_value.?)) {
                            actual_attribute_type = variable.ty.term_value.?;
                        }
                    }
                }
            }

            if (actual_attribute_type) |inner_actual_attribute_type| {
                switch (query_val.op_value) {
                    .some => |op_value| {
                        field_ty = try self.validateValue(namespace, op_value.value, variables, .template);
                        field_ty_location = calcValueLocation(op_value.value);
                    },
                    .none => {
                        field_ty = try self.validateValue(namespace, try terminalToValue(self.allocator, field_name), variables, .template);
                        field_ty_location = field_name.location;
                    },
                }

                var attribute_type_matches = false;
                for (self.check_body_fields.items) |check_body_field| {
                    if (std.mem.eql(u8, check_body_field.rule.term_value.?, valid_head_clause)) {
                        if (check_body_field.getVariable()) |variable| {
                            if (std.mem.eql(u8, variable.name.term_value.?, field_name.term_value.?)) {
                                switch (field_ty.?) {
                                    .builtin => {
                                        if (std.mem.eql(u8, variable.ty.term_value.?, try typeToString(self.allocator, field_ty.?))) {
                                            attribute_type_matches = true;
                                        }
                                    },
                                    else => {},
                                }
                            }
                        }
                    }
                }

                if (!attribute_type_matches) {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorWrongQueryPropType(namespace, try typeToString(self.allocator, field_ty.?), inner_actual_attribute_type, field_ty_location.?);
                    }
                    return error.PreprocessorWrongQueryPropType;
                }
            } else {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorNonExistantQueryProp(namespace, query_name_and_location, field_name, try stringHashMapToSlice(self.allocator, valid_attributes));
                }
                return error.PreprocessorNonExistantQueryProp;
            }
        }
    }

    var inner_import: ?[]const u8 = null;

    if (query.namespaced_head_clause_name.sep_items.len == 2) {
        inner_import = query.namespaced_head_clause_name.sep_items[0].term_value.?;
    }

    return .{ .item = .{
        .name = valid_head_clause,
        .location = query_name_and_location.location,
        .namespace = valid_namespaced_rule.namespace,
        .import = inner_import,
    } };
}

// fn validateDeleteForm(self: *Preprocessor, delete_from: expr.DeleteFrom, variables: []const Variable) !void {
//     const field_ty = try self.validateValue(try terminalToValue(self.allocator, delete_from.var_name), variables);
//     switch (field_ty) {
//         .builtin => {
//             if (self.reporter) |reporter| {
//                 try reporter.preprocessorDeleteInvalidType(try typeToString(self.allocator, field_ty), delete_from.var_name.location);
//             }
//             return error.PreprocessorDeleteInvalidType;
//         },
//         .item => |item| {
//             for (delete_from.sections.sep_items) |section| {
//                 _ = try self.validateBodyClause(section, item);
//             }
//         },
//     }
// }

// fn validateBodyClause(self: *Preprocessor, namespace: Namespace, namespaced_id: expr.NamespacedIdentifier, outer_rule: ?NameAndLocation) !CheckBodyField {
//     var found_body_clause_ty: ?CheckBodyField = null;
//     var valid_body_clauses = std.StringHashMap(void).init(self.allocator);
//     for (self.check_body_fields.items) |check_body_field| {
//         var matching_rule = true;
//         if (outer_rule) |inner_rule| {
//             matching_rule = std.mem.eql(u8, inner_rule.name, check_body_field.rule.term_value.?);
//         }

//         if (matching_rule) {
//             if (std.mem.eql(u8, var_name.term_value.?, check_body_field.clause_name.term_value.?)) {
//                 found_body_clause_ty = check_body_field;
//             }
//             try valid_body_clauses.put(check_body_field.clause_name.term_value.?, {});
//         }
//     }
//     if (found_body_clause_ty) |ty| {
//         return ty;
//     } else {
//         if (outer_rule) |inner_rule| {
//             if (self.reporter) |reporter| {
//                 try reporter.preprocessorNonMatchingBodyClause(namespace, inner_rule, var_name, try stringHashMapToSlice(self.allocator, valid_body_clauses));
//             }
//             return error.PreprocessorNonMatchingBodyClause;
//         } else {
//             if (self.reporter) |reporter| {
//                 try reporter.preprocessorInvalidBodyClause(namespace, var_name, try stringHashMapToSlice(self.allocator, valid_body_clauses));
//             }
//             return error.PreprocessorInvalidBodyClause;
//         }
//     }
// }

fn validateSaveOrDeleteStruct(self: *Preprocessor, namespace: Namespace, save_struct_expr: expr.SaveOrDeleteStruct, variables: []const Variable) !void {
    const check_body_rule = try self.namespacedIdentifierMatchesDeclaration(rule.BodyClause, namespace, save_struct_expr.namespaced_id);
    const attribute_len = check_body_rule.value.attributes.sep_items.len;

    if (attribute_len != save_struct_expr.params.sep_items.len) {
        if (self.reporter) |reporter| {
            const name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, save_struct_expr.namespaced_id);
            try reporter.preprocessorClauseLenMismatch(namespace, "clause", name_and_location, attribute_len, save_struct_expr.params.sep_items.len);
        }
        return error.PreprocessorInvalidBodyClause;
    } else {
        for (save_struct_expr.params.sep_items, 0..) |value, value_index| {
            var type_is_valid = false;
            var actual_type_str: ?[]const u8 = null;

            const ty = try self.validateValue(namespace, value, variables, .template);
            const ty_to_str = try typeToString(self.allocator, ty);

            for (self.check_body_fields.items) |inner_check_body_field| {
                if (try self.compareNamespacedIdentifiers(namespace, save_struct_expr.namespaced_id, inner_check_body_field.namespace, inner_check_body_field.clause_name) and
                    value_index == inner_check_body_field.attribute_index)
                {
                    const other_ty = try self.validateBodyFieldVariantType(namespace, inner_check_body_field.variant);
                    const other_ty_to_str = try typeToString(self.allocator, other_ty);
                    actual_type_str = other_ty_to_str;

                    if (compareTypes(ty, other_ty)) {
                        type_is_valid = true;
                    }
                }
            }

            if (!type_is_valid) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorWrongQueryPropType(namespace, ty_to_str, actual_type_str.?, calcValueLocation(value));
                }
                return error.PreprocessorWrongQueryPropType;
            }
        }
    }

    // return check_body_rule.value.head.name.term_value.?;
}

fn validateSaveExpr(self: *Preprocessor, namespace: Namespace, save_expr: expr.SaveExpr, variables: []const Variable) !void {
    var updated_variables = std.ArrayList(Variable).init(self.allocator);
    try updated_variables.appendSlice(variables);
    try updated_variables.append(.{
        .name = .{ .term_value = "save_string" },
        .ty = .{ .builtin = .string },
    });
    try updated_variables.append(.{
        .name = .{ .term_value = "save_int" },
        .ty = .{ .builtin = .int },
    });

    // var rule_heads = std.ArrayList([]const u8).init(self.allocator);

    for (save_expr.ptr.sep_items) |inner_save_expr| {
        switch (inner_save_expr) {
            // .ident => |ident| {
            //     var matching_ty: ?Type = null;
            //     for (updated_variables.items) |variable| {
            //         if (std.mem.eql(u8, ident.ident.term_value.?, variable.name.term_value.?)) {
            //             matching_ty = variable.ty;
            //         }
            //     }

            //     if (matching_ty) |inner_matching_ty| {
            //         switch (inner_matching_ty) {
            //             .item => {
            //                 // Nothing to do
            //             },
            //             else => {
            //                 if (self.reporter) |reporter| {
            //                     try reporter.preprocessorWrongQueryPropType(namespace, try typeToString(self.allocator, inner_matching_ty), "<HeadClause>.Query", ident.ident.location);
            //                 }
            //                 return error.PreprocessorWrongQueryPropType;
            //             },
            //         }
            //     } else {
            //         if (self.reporter) |reporter| {
            //             try reporter.preprocessorUndeclaredSingleVar(namespace, ident.ident.location);
            //         }
            //         return error.PreprocessorUndeclaredSingleVar;
            //     }
            //     _ = try self.namespacedIdentifierMatchesDeclaration(rule.BodyClause, namespace, ident.namespaced_var_name);

            //     // const check_body_field = try self.validateBodyClause(ident.var_name, null);
            //     // try rule_heads.append(check_body_field.rule.term_value.?);
            // },
            // .query => |query| {
            //     _ = try self.validateQuery(namespace, query.query, updated_variables.items);
            //     // const check_body_field = try self.validateBodyClause(query.var_name, null);
            //     // try rule_heads.append(check_body_field.rule.term_value.?);
            //     _ = try self.namespacedIdentifierMatchesDeclaration(rule.BodyClause, namespace, query.namespaced_var_name);
            // },
            .str => |str| {
                try self.validateSaveOrDeleteStruct(namespace, str, updated_variables.items);
                // try rule_heads.append(rule_name);
            },
        }
    }

    // try self.action_scans.append(.{
    //     .action = .{ .save_expr = save_expr.ptr },
    //     .rule_heads = rule_heads,
    // });
}

fn validateAttributes(self: *Preprocessor, namespace: Namespace, attributes: Optional([]html.Attribute), variables: []const Variable, children: bool) ![]const Variable {
    var new_variables = std.ArrayList(Variable).init(self.allocator);
    try new_variables.appendSlice(variables);

    // disable_bind
    // var bind_attributes = std.ArrayList(Location).init(self.allocator);
    var for_attributes = std.ArrayList(Location).init(self.allocator);
    _ = children;

    switch (attributes) {
        .some => |inner_attributes| {
            for (inner_attributes) |attribute| {
                switch (attribute) {
                    .basic => {},
                    .keyword => |keyword_attribute| {
                        switch (keyword_attribute) {
                            // disable_bind
                            // .bind_attr => |bind_attribute| {
                            //     if (children) {
                            //         if (self.reporter) |reporter| {
                            //             try reporter.preprocessorBindWithChildren(namespace, bind_attribute._0.location);
                            //         }
                            //         return error.PreprocessorBindWithChildren;
                            //     } else {
                            //         _ = try self.validateValue(namespace, bind_attribute.bind_expr, new_variables.items, .template);
                            //         try bind_attributes.append(bind_attribute._0.location);
                            //     }
                            // },
                            // .init_attr => |init_attribute| {
                            //     for (init_attribute.bind_expr.sep_items) |init_as| {
                            //         const ty = try self.validateValue(init_as.value, new_variables.items);
                            //         try new_variables.append(.{
                            //             .name = init_as.var_name,
                            //             .ty = ty,
                            //         });
                            //     }
                            // },
                            .for_attr => |for_attribute| {
                                const item_type = try self.validateQuery(namespace, for_attribute.bind_expr.ptr.query_expr, new_variables.items);
                                try new_variables.append(.{
                                    .name = for_attribute.bind_expr.ptr.loop_var,
                                    .ty = item_type,
                                });
                                try for_attributes.append(for_attribute._0.location);
                                try self.for_loop_scans.append(.{
                                    .for_expr = for_attribute.bind_expr.ptr,
                                    .rule_head = item_type.item.name,
                                });

                                if (optToOpt(for_attribute.bind_expr.ptr.sort)) |sort_expr| {
                                    for (sort_expr.sort_vals.sep_items) |sort_val| {
                                        const sort_by_ty = try self.validateValue(namespace, sort_val.sort_by, new_variables.items, .template);

                                        if (!compareTypes(.{ .builtin = .int }, sort_by_ty) and !compareTypes(.{ .builtin = .string }, sort_by_ty)) {
                                            if (self.reporter) |reporter| {
                                                const sort_by_ty_str = try typeToString(self.allocator, sort_by_ty);
                                                try reporter.preprocessorSortItemNotInt(namespace, sort_by_ty_str, calcValueLocation(sort_val.sort_by));
                                            }
                                            return error.PreprocessorSortItemNotInt;
                                        }

                                        if (optToOpt(sort_val.invert)) |sort_direction| {
                                            const sort_direction_ty = try self.validateValue(namespace, sort_direction, new_variables.items, .template);

                                            if (!compareTypes(.{ .builtin = .boolean }, sort_direction_ty)) {
                                                if (self.reporter) |reporter| {
                                                    const sort_direction_ty_str = try typeToString(self.allocator, sort_direction_ty);
                                                    try reporter.preprocessorSortDirectionNotBool(namespace, sort_direction_ty_str, calcValueLocation(sort_direction));
                                                }
                                                return error.PreprocessorSortDirectionNotBool;
                                            }
                                        }
                                    }
                                }

                                if (optToOpt(for_attribute.bind_expr.ptr.page)) |page_expr| {
                                    const page_index_ty = try self.validateValue(namespace, page_expr.page_index, new_variables.items, .template);
                                    const page_size_ty = try self.validateValue(namespace, page_expr.page_size, new_variables.items, .template);

                                    if (!compareTypes(.{ .builtin = .int }, page_index_ty)) {
                                        if (self.reporter) |reporter| {
                                            const page_index_ty_str = try typeToString(self.allocator, page_index_ty);
                                            try reporter.preprocessorPageIndexNotInt(namespace, page_index_ty_str, calcValueLocation(page_expr.page_index));
                                        }
                                        return error.PreprocessorSortItemNotInt;
                                    }

                                    if (!compareTypes(.{ .builtin = .int }, page_size_ty)) {
                                        if (self.reporter) |reporter| {
                                            const page_size_ty_str = try typeToString(self.allocator, page_size_ty);
                                            try reporter.preprocessorPageSizeNotInt(namespace, page_size_ty_str, calcValueLocation(page_expr.page_size));
                                        }
                                        return error.PreprocessorSortItemNotInt;
                                    }
                                }
                            },
                            // .delete_attr => |delete_attribute| {
                            //     for (delete_attribute.bind_expr.ptr.*.sep_items) |struct_or_from| {
                            //         switch (struct_or_from) {
                            //             .str => |str| {
                            //                 const rule_name = try self.validateSaveOrDeleteStruct(str, new_variables.items);
                            //                 var rule_heads = std.ArrayList([]const u8).init(self.allocator);
                            //                 try rule_heads.append(rule_name);
                            //                 try self.action_scans.append(.{
                            //                     .action = .{ .delete_expr = delete_attribute.bind_expr.ptr },
                            //                     .rule_heads = rule_heads,
                            //                 });
                            //             },
                            //             .from => |from| {
                            //                 try self.validateDeleteForm(from, new_variables.items);
                            //             },
                            //         }
                            //     }
                            // },
                            .save_attr => |save_attr| {
                                self.inside_save = save_attr.bind_expr.ptr;
                                try self.validateSaveExpr(namespace, save_attr.bind_expr, new_variables.items);
                                self.inside_save = null;
                            },
                        }
                    },
                }
            }
        },
        .none => {},
    }

    // disable_bind
    // if (bind_attributes.items.len > 1) {
    //     if (self.reporter) |reporter| {
    //         try reporter.preprocessorDuplicateAttribute(namespace, "bind", bind_attributes.items[1]);
    //     }
    //     return error.PreprocessorDuplicateAttribute;
    // }

    if (for_attributes.items.len > 1) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorDuplicateAttribute(namespace, "for", for_attributes.items[1]);
        }
        return error.PreprocessorDuplicateAttribute;
    }

    // disable_bind
    // if (for_attributes.items.len > 0 and bind_attributes.items.len > 0) {
    //     if (self.reporter) |reporter| {
    //         try reporter.preprocessorBindAndFor(namespace, for_attributes.items[0], bind_attributes.items[0]);
    //     }
    //     return error.PreprocessorBindAndFor;
    // }

    return new_variables.items;
}

fn validateRef(self: *Preprocessor, namespace: Namespace, namespaced_ident: expr.NamespacedIdentifier, args: Optional(html.RefArgs), variables: []const Variable, delayed: bool, template_call_args_location: Location) !void {
    const namespaced_matching_template = try self.namespacedIdentifierMatchesDeclaration(template.Template, namespace, namespaced_ident);
    const inner_matching_template = namespaced_matching_template.value;
    const template_args_location = Location.range(inner_matching_template._1.location, inner_matching_template._2.location);
    const namespaced_ident_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, namespaced_ident);

    if (delayed) {
        if (optToOpt(inner_matching_template.args)) |inner_args| {
            if (inner_args.sep_items.len < 1 or inner_args.sep_items[0].ty.sep_items.len != 1 or
                !std.mem.eql(u8, inner_args.sep_items[0].ty.sep_items[0].term_value.?, "HTML"))
            {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorTemplateMissingChildrenArg(namespace, namespaced_ident_name_and_location, template_args_location);
                }
                return error.PreprocessorTemplateMissingChildrenArg;
            }
        } else {
            if (self.reporter) |reporter| {
                try reporter.preprocessorTemplateMissingChildrenArg(namespace, namespaced_ident_name_and_location, template_args_location);
            }
            return error.PreprocessorTemplateMissingChildrenArg;
        }
    }

    var template_args = std.ArrayList(template.TemplateArg).init(self.allocator);
    var call_args = std.ArrayList(expr.Value).init(self.allocator);

    if (optToOpt(inner_matching_template.args)) |inner_template_args| {
        for (inner_template_args.sep_items, 0..) |template_arg, template_arg_index| {
            // Skip the 'children: HTML' arg since it's added later
            if (!delayed or template_arg_index != 0) {
                try template_args.append(template_arg);
            }
        }
    }

    if (optToOpt(args)) |inner_args| {
        try call_args.appendSlice(inner_args.sep_items);
    }

    if (template_args.items.len != call_args.items.len) {
        if (delayed) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorDelayedTemplateArgLenMismatch(namespace, namespaced_ident_name_and_location, template_args.items.len, call_args.items.len, template_args_location, template_call_args_location);
            }
            return error.PreprocessorDelayedTemplateArgLenMismatch;
        } else {
            if (self.reporter) |reporter| {
                try reporter.preprocessorImmediateTemplateArgLenMismatch(namespace, namespaced_ident_name_and_location, template_args.items.len, call_args.items.len, template_args_location, template_call_args_location);
            }
            return error.PreprocessorImmediateTemplateArgLenMismatch;
        }
    } else {
        for (template_args.items, call_args.items) |template_arg, call_arg| {
            const call_arg_ty = try self.validateValue(namespace, call_arg, variables, .template);
            const call_arg_ty_str = try typeToString(self.allocator, call_arg_ty);
            const template_arg_ty = try self.validateType(namespace, template_arg.ty);
            const template_arg_ty_str = try typeToString(self.allocator, template_arg_ty);

            if (!compareTypes(call_arg_ty, template_arg_ty)) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorWrongQueryPropType(namespace, call_arg_ty_str, template_arg_ty_str, calcValueLocation(call_arg));
                }
                return error.PreprocessorWrongQueryPropType;
            }
        }
    }
}

fn validateHtml(self: *Preprocessor, namespace: Namespace, inner_html: html.HTML, variables: []const Variable) !void {
    switch (inner_html) {
        .immediate_el => |immediate_el| {
            _ = try self.validateAttributes(namespace, immediate_el.attributes, variables, false);
        },
        .delayed_el => |delayed_el| {
            const updated_variables = try self.validateAttributes(namespace, delayed_el.attributes, variables, delayed_el.children.len > 0);
            for (delayed_el.children) |child| {
                try self.validateHtml(namespace, child, updated_variables);
            }
        },
        .embedded_value => |embedded_value| {
            _ = try self.validateValue(namespace, embedded_value.value, variables, .template);
        },
        .quoted_text => {},
        .immediate_ref => |immediate_ref| {
            const template_call_args_location = Location.range(immediate_ref._1.location, immediate_ref._2.location);
            try self.validateRef(namespace, immediate_ref.ref, immediate_ref.args, variables, false, template_call_args_location);
        },
        .delayed_ref => |delayed_ref| {
            const template_call_args_location = Location.range(delayed_ref._1.location, delayed_ref._2.location);
            try self.validateRef(namespace, delayed_ref.B_match_open, delayed_ref.args, variables, true, template_call_args_location);
            for (delayed_ref.children) |child| {
                try self.validateHtml(namespace, child, variables);
            }
        },
    }
}

fn validateTemplates(self: *Preprocessor) !void {
    for (self.templates.items, 0..) |namespaced_inner_template, inner_template_index| {
        const inner_template = namespaced_inner_template.value;
        for (self.templates.items, 0..) |namespaced_inner2_template, inner2_template_index| {
            const inner2_template = namespaced_inner2_template.value;
            if (inner_template_index != inner2_template_index and std.mem.eql(u8, inner_template.name.term_value.?, inner2_template.name.term_value.?)) {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorDuplicateTemplateName(namespaced_inner_template.namespace, inner_template.name, inner2_template.name);
                }
                return error.PreprocessorDuplicateTemplateName;
            }
        }

        var variables = std.ArrayList(Variable).init(self.allocator);

        try variables.append(.{
            .name = .{
                .variant = V.IDENTIFIER,
                .term_value = "session",
            },
            .ty = .{
                .builtin = .session,
            },
        });

        switch (inner_template.args) {
            .some => |args| {
                for (args.sep_items, 0..) |arg, arg_index| {
                    for (args.sep_items, 0..) |inner_arg, inner_arg_index| {
                        if (arg_index != inner_arg_index and std.mem.eql(u8, arg.name.term_value.?, inner_arg.name.term_value.?)) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorDuplicateTemplateArg(namespaced_inner_template.namespace, arg.name, inner_arg.name);
                            }
                            return error.PreprocessorDuplicateTemplateArg;
                        }
                    }

                    const ty = try self.validateType(namespaced_inner_template.namespace, arg.ty);
                    try variables.append(.{ .name = arg.name, .ty = ty });
                }
            },
            .none => {},
        }

        try self.validateHtml(namespaced_inner_template.namespace, inner_template.html, variables.items);
    }
}

fn isValidClauseType(value: []const u8) bool {
    const valid_types: []const []const u8 = &.{
        "String",
        "Session",
        "Id",
        "Int",
        "Bool",
        "Float",
    };

    for (valid_types) |valid_type| {
        if (std.mem.eql(u8, value, valid_type)) {
            return true;
        }
    }
    return false;
}

fn validateClauseType(self: *Preprocessor, namespace: Namespace, ty: Terminal(V.IDENTIFIER)) !void {
    const value = ty.term_value.?;
    if (!isValidClauseType(value)) {
        if (self.reporter) |reporter| {
            try reporter.preprocessorInvalidClauseType(namespace, ty, "'Id', 'Session', 'Int', 'Float', 'Bool' or 'String'");
            return error.PreprocessorInvalidClauseType;
        }
    }
}

// pub fn validateHeadAttribute(self: *Preprocessor, namespace: Namespace, inner_rule: rule.Rule, head_attribute: rule.HeadAttribute) !void {
//     switch (head_attribute) {
//         .variable => |variable| {
//             var is_used = false;

//             for (self.check_body_fields.items) |field| {
//                 if (std.mem.eql(u8, field.rule.term_value.?, inner_rule.head.name.term_value.?) and
//                     std.mem.eql(u8, field.field.term_value.?, variable.term_value.?))
//                 {
//                     is_used = true;
//                 }
//             }

//             if (!is_used) {
//                 if (self.reporter) |reporter| {
//                     try reporter.preprocessorUndeclaredAttribute(namespace, variable);
//                 }

//                 return error.PreprocessorUndeclaredAttribute;
//             }
//         },
//         .value => |value| {
//             const value_ty = try self.validateValue(namespace, value, &.{});
//             _ = value_ty;
//         },
//     }
// }

pub fn compareNamespacedIdentifiers(self: *Preprocessor, importer_namespace0: Namespace, id0: expr.NamespacedIdentifier, importer_namespace1: Namespace, id1: expr.NamespacedIdentifier) !bool {
    const resolved_ident0 = try self.resolvedIdent(importer_namespace0, id0);
    const resolved_ident1 = try self.resolvedIdent(importer_namespace1, id1);

    return resolved_ident0.resolved_namespace.hash == resolved_ident1.resolved_namespace.hash and
        std.mem.eql(u8, resolved_ident0.ident.name, resolved_ident1.ident.name);
}

pub fn namespacedIdToString(allocator: std.mem.Allocator, id: expr.NamespacedIdentifier) []const u8 {
    var result: []const u8 = "";
    for (id.sep_items) |item| {
        result = std.mem.concat(allocator, u8, &.{ result, item.term_value.? });
    }
    return result;
}

pub fn namespacedIdLocation(id: expr.NamespacedIdentifier) Location {
    if (id.sep_items.len == 0) {
        return Location.zero;
    } else {
        return Location.range(id.sep_items[0].location, id.sep_items[id.sep_items.len - 1].location);
    }
}

fn validateRules(self: *Preprocessor) !std.ArrayList(HeadRuleField) {
    var head_rule_fields = std.ArrayList(HeadRuleField).init(self.allocator);

    for (self.rules.items) |inner_rule| {
        var reduced_variables = std.ArrayList(Variable).init(self.allocator);

        for (inner_rule.value.head.attributes.sep_items) |head_attribute| {
            var variables = std.ArrayList(Variable).init(self.allocator);

            for (self.check_body_fields.items) |field| {
                if (field.namespace.hash == inner_rule.namespace.hash and
                    std.mem.eql(u8, field.rule.term_value.?, inner_rule.value.head.name.term_value.?))
                {
                    if (field.getVariable()) |variable| {
                        const ty = try self.validateTypeIdentifier(inner_rule.namespace, variable.ty);
                        try variables.append(.{ .name = variable.name, .mutable = false, .ty = ty });
                    }
                }
            }

            switch (head_attribute) {
                .reduce => |reduce| {
                    const reduced_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, reduce.reduce_function);
                    const body_property_name_and_location = termToNameAndLocation(reduce.body_property);

                    // find function

                    const namespaced_inner_function = try self.namespacedIdentifierMatchesDeclaration(function.Function, inner_rule.namespace, reduce.reduce_function);
                    const inner_function = namespaced_inner_function.value;

                    // add function return type to reduced_variables

                    const return_ty = try self.validateTypeIdentifier(namespaced_inner_function.namespace, inner_function.return_type);
                    const return_ty_name = try typeToString(self.allocator, return_ty);
                    try reduced_variables.append(.{ .name = reduce.name, .mutable = false, .ty = return_ty });

                    // init value

                    const init_ty = try self.validateValue(inner_rule.namespace, reduce.init_value, &.{}, .rule);
                    const init_ty_location = calcValueLocation(reduce.init_value);
                    const init_ty_name = try typeToString(self.allocator, init_ty);

                    if (!compareTypes(init_ty, return_ty)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorReducerInitTypeMismatch(inner_rule.namespace, body_property_name_and_location, return_ty_name, init_ty_location, init_ty_name);
                        }
                        return error.PreprocessorReducerInitTypeMismatch;
                    }

                    // ensure function has the right amount of arguments

                    var arg_count: usize = 0;

                    if (optToOpt(inner_function.args)) |args| {
                        arg_count = args.sep_items.len;

                        if (arg_count == 3) {
                            // ensure the first arg type is always bool

                            const first_arg_ty = try self.validateTypeIdentifier(namespaced_inner_function.namespace, args.sep_items[0].ty);

                            if (!compareTypes(.{ .builtin = .boolean }, first_arg_ty)) {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorReducerFirstTypeMismatch(inner_rule.namespace, namespaced_inner_function.namespace, reduced_name_and_location, args.sep_items[0].ty);
                                }
                                return error.PreprocessorReducerFirstTypeMismatch;
                            }

                            // ensure the function return type is the same as the second arg type

                            const second_arg_ty = try self.validateTypeIdentifier(namespaced_inner_function.namespace, args.sep_items[1].ty);

                            if (!compareTypes(return_ty, second_arg_ty)) {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorReducerSecondTypeMismatch(inner_rule.namespace, namespaced_inner_function.namespace, reduced_name_and_location, args.sep_items[1].ty, inner_function.return_type);
                                }
                                return error.PreprocessorReducerSecondTypeMismatch;
                            }

                            // ensure the second argument to 'reduce' has a type equal to the third argument of the function

                            const def_third_arg_ty = try self.validateTypeIdentifier(namespaced_inner_function.namespace, args.sep_items[2].ty);
                            const def_third_arg_ty_name = try typeToString(self.allocator, def_third_arg_ty);

                            const ref_third_arg_value = try terminalToValue(self.allocator, reduce.body_property);
                            const ref_third_arg_ty = try self.validateValue(inner_rule.namespace, ref_third_arg_value, variables.items, .rule);
                            const ref_third_arg_ty_name = try typeToString(self.allocator, ref_third_arg_ty);

                            if (!compareTypes(def_third_arg_ty, ref_third_arg_ty)) {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorReducerThirdTypeMismatch(inner_rule.namespace, namespaced_inner_function.namespace, body_property_name_and_location, args.sep_items[2].ty, ref_third_arg_ty_name, def_third_arg_ty_name);
                                }
                                return error.PreprocessorReducerThirdTypeMismatch;
                            }

                            // TODO - additional validation around missing primary values and non-primaries
                        }
                    }

                    if (arg_count != 3) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorWrongReducerArgCount(inner_rule.namespace, namespaced_inner_function.namespace, reduced_name_and_location, arg_count, inner_function.name.location);
                        }
                        return error.PreprocessorWrongReducerArgCount;
                    }

                    try head_rule_fields.append(.{ .head_rule = inner_rule, .variable = .{ .name = reduce.name, .ty = return_ty } });
                },
                .value => |inner_value| {
                    var combined_variables = std.ArrayList(Variable).init(self.allocator);
                    try combined_variables.appendSlice(reduced_variables.items);
                    try combined_variables.appendSlice(variables.items);
                    const ty = try self.validateValue(inner_rule.namespace, inner_value.value, combined_variables.items, .rule);
                    try head_rule_fields.append(.{ .head_rule = inner_rule, .variable = .{ .name = inner_value.name, .ty = ty } });
                },
                .body_property => |body_property| {
                    const inner_value = try terminalToValue(self.allocator, body_property);
                    const ty = try self.validateValue(inner_rule.namespace, inner_value, variables.items, .rule);
                    try head_rule_fields.append(.{ .head_rule = inner_rule, .variable = .{ .name = body_property, .ty = ty } });
                },
            }
        }
    }

    // ensure at least one body field is primary

    for (self.rules.items) |namespaced_rule| {
        const inner_rule = namespaced_rule.value;
        var has_primary = false;
        for (self.check_body_fields.items) |field| {
            if (std.mem.eql(u8, field.rule.term_value.?, inner_rule.head.name.term_value.?)) {
                if (field.getVariable()) |variable| {
                    if (variable.primary_key) |_| {
                        has_primary = true;
                        break;
                    }
                }
            }
        }

        if (!has_primary) {
            if (self.reporter) |reporter| {
                try reporter.preprocessorMissingPrimaryKey(namespaced_rule.namespace, inner_rule.head.name);
            }

            return error.PreprocessorMissingPrimaryKey;
        }
    }

    for (self.rules.items) |namespaced_rule| {
        const inner_rule = namespaced_rule.value;
        const namespace = namespaced_rule.namespace;
        for (inner_rule.body.sep_items, 0..) |body_clause, index| {
            for (inner_rule.body.sep_items, 0..) |inner_body_clause, inner_index| {
                if (index != inner_index and try self.compareNamespacedIdentifiers(namespace, body_clause.namespaced_ident, namespace, inner_body_clause.namespaced_ident)) {
                    if (self.reporter) |reporter| {
                        const location0 = namespacedIdLocation(body_clause.namespaced_ident);
                        const location1 = namespacedIdLocation(inner_body_clause.namespaced_ident);
                        try reporter.preprocessorDuplicateBodyClause(namespaced_rule.namespace, location0, location1);
                    }

                    return error.PreprocessorDuplicateBodyClause;
                }
            }
        }
    }

    // duplicate rules are not allowed

    for (self.rules.items, 0..) |namespaced_rule, index| {
        for (self.rules.items, 0..) |inner_namespaced_rule, inner_index| {
            const name = namespaced_rule.value.head.name.term_value.?;
            const inner_name = inner_namespaced_rule.value.head.name.term_value.?;
            if (index != inner_index and namespaced_rule.namespace.hash == inner_namespaced_rule.namespace.hash and std.mem.eql(u8, name, inner_name)) {
                if (self.reporter) |reporter| {
                    const location = namespaced_rule.value.head.name.location;
                    const inner_location = inner_namespaced_rule.value.head.name.location;
                    try reporter.preprocessorDuplicateRuleName(namespaced_rule.namespace, location, inner_location);
                }
                return error.PreprocessorDuplicateRuleName;
            }
        }
    }

    for (self.check_body_fields.items, 0..) |field, index| {
        for (self.check_body_fields.items, 0..) |inner_field, inner_index| {
            if (index != inner_index) {
                const field_ty = try self.validateBodyFieldVariantType(field.namespace, field.variant);
                const inner_field_ty = try self.validateBodyFieldVariantType(inner_field.namespace, inner_field.variant);

                const field_ty_name_and_location = try self.checkBodyFieldTyNameAndLocation(field.namespace, field);
                const inner_field_ty_name_and_location = try self.checkBodyFieldTyNameAndLocation(inner_field.namespace, inner_field);

                // for a rule, all the field names of clauses need to have same type

                if (std.mem.eql(u8, field.rule.term_value.?, inner_field.rule.term_value.?) and
                    field.namespace.hash == inner_field.namespace.hash and
                    field.sameVariableName(inner_field))
                {
                    if (!compareTypes(field_ty, inner_field_ty)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorNamedFieldTypeMismatch(field.namespace, field.attribute_index, field_ty_name_and_location, inner_field_ty_name_and_location);
                        }
                        return error.PreprocessorFieldTypeMismatch;
                    }

                    if (field.getPrimaryKey()) |primary_key| {
                        if (inner_field.getPrimaryKey()) |_| {} else {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorNamedFieldPrimarinessMismatch(inner_field.namespace, inner_field.attribute_index, inner_field.location(), primary_key);
                            }
                            return error.PreprocessorFieldPrimarinessMismatch;
                        }
                    } else {
                        if (inner_field.getPrimaryKey()) |inner_primary_key| {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorNamedFieldPrimarinessMismatch(field.namespace, field.attribute_index, field.location(), inner_primary_key);
                            }
                            return error.PreprocessorFieldPrimarinessMismatch;
                        }
                    }
                }

                // for a clause, all field indexes need to have same primariness and type (and fields need to have same length)

                if (try self.compareNamespacedIdentifiers(field.namespace, field.clause_name, inner_field.namespace, inner_field.clause_name)) {
                    if (field.attribute_len != inner_field.attribute_len) {
                        if (self.reporter) |reporter| {
                            const location0 = namespacedIdLocation(field.clause_name);
                            const location1 = namespacedIdLocation(inner_field.clause_name);
                            try reporter.preprocessorFieldLenMismatch(field.namespace, inner_field.namespace, location0, field.attribute_len, location1, inner_field.attribute_len);
                        }
                        return error.PreprocessorFieldLenMismatch;
                    }

                    if (field.attribute_index == inner_field.attribute_index) {
                        if (!compareTypes(field_ty, inner_field_ty)) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorIndexedFieldTypeMismatch(field.namespace, field.attribute_index, field_ty_name_and_location, inner_field_ty_name_and_location);
                            }
                            return error.PreprocessorFieldTypeMismatch;
                        }

                        if (field.getPrimaryKey()) |primary_key| {
                            if (inner_field.getPrimaryKey()) |_| {} else {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorIndexedFieldPrimarinessMismatch(field.namespace, field.attribute_index, inner_field.location(), primary_key);
                                }
                                return error.PreprocessorFieldPrimarinessMismatch;
                            }
                        } else {
                            if (inner_field.getPrimaryKey()) |inner_primary_key| {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorIndexedFieldPrimarinessMismatch(field.namespace, field.attribute_index, field.location(), inner_primary_key);
                                }
                                return error.PreprocessorFieldPrimarinessMismatch;
                            }
                        }
                    }
                }
            }
        }
    }

    return head_rule_fields;
}

fn checkBodyFieldTyNameAndLocation(self: *Preprocessor, namespace: Namespace, check_body_field: CheckBodyField) !NameAndLocation {
    switch (check_body_field.variant) {
        .value => |value| {
            const ty = try self.validateValue(namespace, value, &.{}, .rule);
            const ty_str = try typeToString(self.allocator, ty);
            return .{
                .name = ty_str,
                .location = calcValueLocation(value),
            };
        },
        .variable => |variable| {
            return .{
                .name = variable.ty.term_value.?,
                .location = variable.ty.location,
            };
        },
    }
}

pub fn validateTypeIdentifier(self: *Preprocessor, namespace: Namespace, identifier: Terminal(V.IDENTIFIER)) !Type {
    const sep_items = try self.allocator.dupe(Terminal(V.IDENTIFIER), &.{identifier});
    return try self.validateType(namespace, .{ .sep_items = sep_items });
}

pub fn validateStatements(self: *Preprocessor, namespace: Namespace, statements: []const function.Statement, variables: []const Variable, return_ty: Type, return_ty_location: Location, validation_context: ValidationContext) !bool {
    var updated_variables = std.ArrayList(Variable).init(self.allocator);
    try updated_variables.appendSlice(variables);

    var always_returning = false;

    for (statements) |statement| {
        switch (statement) {
            .if_statement => |if_statement| {
                var inner_values = std.ArrayList(expr.Value).init(self.allocator);

                var inner_always_returning = try self.validateStatements(namespace, if_statement.body.inner_statements, updated_variables.items, return_ty, return_ty_location, validation_context);

                for (if_statement.if_else_statements) |if_else_statement| {
                    if (!try self.validateStatements(namespace, if_else_statement.body.inner_statements, updated_variables.items, return_ty, return_ty_location, validation_context)) {
                        inner_always_returning = false;
                    }

                    try inner_values.append(if_else_statement.body.value);
                }

                if (optToOpt(if_statement.else_statement)) |else_statement| {
                    if (!try self.validateStatements(namespace, else_statement.inner_statements, updated_variables.items, return_ty, return_ty_location, validation_context)) {
                        inner_always_returning = false;
                    }
                }

                for (inner_values.items) |inner_value| {
                    const ty = try self.validateValue(namespace, inner_value, updated_variables.items, validation_context);
                    const expected_type = .{ .builtin = .boolean };

                    if (!std.meta.eql(ty, expected_type)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorIfStatementValueNotBool(namespace, try typeToString(self.allocator, ty), calcValueLocation(inner_value));
                        }
                        return error.PreprocessorIfStatementValueNotBool;
                    }
                }

                if (inner_always_returning) {
                    always_returning = true;
                }
            },
            .return_statement => |return_statement| {
                if (optToOpt(return_statement.value)) |value| {
                    const ty = try self.validateValue(namespace, value, updated_variables.items, validation_context);
                    if (!std.meta.eql(ty, return_ty)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorWrongReturnType(namespace, try typeToString(self.allocator, ty), try typeToString(self.allocator, return_ty), calcValueLocation(value), return_ty_location);
                        }
                        return error.PreprocessorWrongReturnType;
                    }
                } else {
                    const void_type: Type = .{ .builtin = .void };
                    if (!std.meta.eql(void_type, return_ty)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorWrongReturnType(namespace, "Void", try typeToString(self.allocator, return_ty), return_statement._0.location, return_ty_location);
                        }
                        return error.PreprocessorWrongReturnType;
                    }
                }

                always_returning = true;
            },
            .var_init_statement => |var_init_statement| {
                for (variables) |variable| {
                    if (std.mem.eql(u8, var_init_statement.name.term_value.?, variable.name.term_value.?)) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorVariableShadows(namespace, var_init_statement.name, variable.name);
                        }
                        return error.PreprocessorVariableShadows;
                    }
                }

                const value_ty = try self.validateValue(namespace, var_init_statement.value, updated_variables.items, validation_context);

                const ty = try self.validateTypeIdentifier(namespace, var_init_statement.ty);
                try updated_variables.append(.{
                    .name = var_init_statement.name,
                    .ty = ty,
                    .mutable = true,
                });

                if (!std.meta.eql(value_ty, ty)) {
                    if (self.reporter) |reporter| {
                        const correct_type = try typeToString(self.allocator, ty);
                        const wrong_type = try typeToString(self.allocator, value_ty);
                        try reporter.preprocessorAssignNotMatchingType(namespace, correct_type, wrong_type, calcValueLocation(var_init_statement.value));
                    }
                    return error.PreprocessorAssignNotMatchingType;
                }
            },
            .var_assign_statement => |var_assign_statement| {
                const value_ty = try self.validateValue(namespace, var_assign_statement.value, updated_variables.items, validation_context);

                var variable_index: usize = updated_variables.items.len;

                var var_found = false;
                while (variable_index > 0) {
                    variable_index -= 1;
                    const variable = updated_variables.items[variable_index];
                    if (std.mem.eql(u8, var_assign_statement.name.term_value.?, variable.name.term_value.?)) {
                        if (!variable.mutable) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorIdentifierIsNotMutable(namespace, var_assign_statement.name.term_value.?, var_assign_statement.name.location);
                            }
                            return error.PreprocessorIdentifierIsNotMutable;
                        } else if (!std.meta.eql(value_ty, variable.ty)) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorExistingAssignNotMatchingType(namespace, try typeToString(self.allocator, variable.ty), calcValueLocation(var_assign_statement.value), variable.name.location);
                            }
                            return error.PreprocessorExistingAssignNotMatchingType;
                        } else {
                            var_found = true;
                        }
                    }
                }

                if (!var_found) {
                    if (self.reporter) |reporter| {
                        try reporter.preprocessorVariableNotDefined(namespace, var_assign_statement.name.location);
                    }
                    return error.PreprocessorVariableNotDefined;
                }
            },
            .value_statement => |value_statement| {
                _ = try self.validateValue(namespace, value_statement.value, updated_variables.items, validation_context);
            },
        }
    }

    return always_returning;
}

pub fn validateFunctions(self: *Preprocessor) !void {
    for (self.functions.items) |inner_function| {
        var variables = std.ArrayList(Variable).init(self.allocator);

        if (optToOpt(inner_function.value.args)) |args| {
            for (args.sep_items) |arg| {
                const ty = try self.validateTypeIdentifier(inner_function.namespace, arg.ty);
                try variables.append(.{
                    .name = arg.name,
                    .ty = ty,
                });
            }
        }
        const return_ty = try self.validateTypeIdentifier(inner_function.namespace, inner_function.value.return_type);

        const always_returning = try self.validateStatements(inner_function.namespace, inner_function.value.statements, variables.items, return_ty, inner_function.value.return_type.location, .function);

        if (!always_returning and !compareTypes(return_ty, .{ .builtin = .void })) {
            if (self.reporter) |reporter| {
                const return_ty_str = try typeToString(self.allocator, return_ty);
                try reporter.preprocessorMissingReturn(inner_function.namespace, inner_function.value.name, return_ty_str);
            }
            return error.PreprocessorMissingReturn;
        }
    }
}

fn isBodyClause(declaration: Declaration) bool {
    switch (declaration.variant) {
        .body_clause => return true,
        else => return false,
    }
}

pub fn validateDeclarations(self: *Preprocessor) !void {
    for (self.declarations.items, 0..) |declaration, index| {
        for (self.declarations.items, 0..) |inner_declaration, inner_index| {
            if (index != inner_index and declaration.qualified_hash == inner_declaration.qualified_hash and
                (!isBodyClause(declaration) or !isBodyClause(inner_declaration)))
            {
                if (self.reporter) |reporter| {
                    try reporter.preprocessorConflictingDeclarations(declaration.namespace, declaration, inner_declaration);
                }
                return error.PreprocessorConflictingDeclarations;
            }
        }
    }
}

pub fn calcNamespacedIdentHash(namespaced_ident: expr.NamespacedIdentifier) u64 {
    var hasher = std.hash.XxHash3.init(0);

    for (namespaced_ident.sep_items) |item| {
        hasher.update(item.term_value.?);
    }

    return hasher.final();
}

pub fn validateTests(self: *Preprocessor) !void {
    for (self.tests.items) |inner_test| {
        switch (inner_test.value) {
            .fn_test => |fn_test| {
                _ = try self.validateStatements(inner_test.namespace, fn_test.statements, &.{}, .{ .builtin = .void }, Location.zero, .function_test);
            },
            .query_test => |query_test| {
                for (query_test.input_clauses.sep_items) |input_clause| {
                    const body_clause = try self.namespacedIdentifierMatchesDeclaration(rule.BodyClause, inner_test.namespace, input_clause.namespaced_ident);
                    const input_clause_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, input_clause.namespaced_ident);
                    const body_clause_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, body_clause.value.namespaced_ident);

                    if (body_clause.value.attributes.sep_items.len != input_clause.literal_values.sep_items.len) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorClauseLenMismatch(inner_test.namespace, "clause", input_clause_name_and_location, body_clause.value.attributes.sep_items.len, input_clause.literal_values.sep_items.len);
                        }
                        return error.PreprocessorInvalidBodyClause;
                    } else {
                        for (body_clause.value.attributes.sep_items, input_clause.literal_values.sep_items) |body_attribute, literal_value| {
                            const body_attribute_ty = outer: {
                                switch (body_attribute) {
                                    .value => |value| break :outer try self.validateValue(inner_test.namespace, value, &.{}, .function),
                                    .variable => |variable| break :outer try self.validateTypeIdentifier(inner_test.namespace, variable.ty),
                                }
                            };

                            const literal_value_ty = literalType(literal_value);

                            const body_attribute_ty_str = try typeToString(self.allocator, body_attribute_ty);
                            const literal_value_ty_str = try typeToString(self.allocator, literal_value_ty);

                            if (intLike(body_attribute_ty) and intLike(literal_value_ty)) {
                                // do nothing
                            } else if (!compareTypes(body_attribute_ty, literal_value_ty)) {
                                if (self.reporter) |reporter| {
                                    try reporter.preprocessorWrongQueryTestType(inner_test.namespace, body_clause.namespace, "body clause", literal_value_ty_str, body_attribute_ty_str, literalLocation(literal_value), body_clause_name_and_location.location);
                                }
                                return error.PreprocessorWrongQueryTestType;
                            }
                        }
                    }
                }

                var existing_namespaced_ident_hash: ?struct { hash: u64, name_and_location: NameAndLocation } = null;

                for (query_test.expected_output_rule_heads.sep_items) |output_clause| {
                    const rule_head = try self.namespacedIdentifierMatchesDeclaration(rule.Rule, inner_test.namespace, output_clause.namespaced_ident);
                    const input_clause_name_and_location = try namespacedIdentifierToNameAndLocation(self.allocator, output_clause.namespaced_ident);
                    const rule_head_name_and_location = termToNameAndLocation(rule_head.value.head.name);

                    const namespaced_ident_hash = calcNamespacedIdentHash(output_clause.namespaced_ident);
                    if (existing_namespaced_ident_hash) |existing| {
                        if (existing.hash != namespaced_ident_hash) {
                            if (self.reporter) |reporter| {
                                try reporter.preprocessorQueryTestMultipleRules(inner_test.namespace, existing.name_and_location, rule_head_name_and_location);
                            }
                            return error.PreprocessorQueryTestMultipleRules;
                        }
                    }
                    existing_namespaced_ident_hash = .{ .hash = namespaced_ident_hash, .name_and_location = rule_head_name_and_location };

                    if (rule_head.value.head.attributes.sep_items.len != output_clause.literal_values.sep_items.len) {
                        if (self.reporter) |reporter| {
                            try reporter.preprocessorClauseLenMismatch(inner_test.namespace, "rule", input_clause_name_and_location, rule_head.value.head.attributes.sep_items.len, output_clause.literal_values.sep_items.len);
                        }
                        return error.PreprocessorInvalidBodyClause;
                    } else {
                        for (self.check_body_fields.items) |check_body_field| {
                            if (check_body_field.namespace.hash == rule_head.namespace.hash and
                                std.mem.eql(u8, check_body_field.rule.term_value.?, rule_head.value.head.name.term_value.?))
                            {
                                if (check_body_field.getVariable()) |variable| {
                                    if (variable.rule_attribute_index) |rule_attribute_index| {
                                        const field_ty = try self.validateBodyFieldVariantType(check_body_field.namespace, check_body_field.variant);
                                        const literal_value = output_clause.literal_values.sep_items[rule_attribute_index];
                                        const literal_value_ty = literalType(literal_value);

                                        const field_ty_str = try typeToString(self.allocator, field_ty);
                                        const literal_value_ty_str = try typeToString(self.allocator, literal_value_ty);

                                        if (intLike(field_ty) and intLike(literal_value_ty)) {
                                            // do nothing
                                        } else if (!compareTypes(field_ty, literal_value_ty)) {
                                            if (self.reporter) |reporter| {
                                                try reporter.preprocessorWrongQueryTestType(inner_test.namespace, rule_head.namespace, "rule head", literal_value_ty_str, field_ty_str, literalLocation(literal_value), rule_head_name_and_location.location);
                                            }
                                            return error.PreprocessorWrongQueryTestType;
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            },
        }
    }
}

pub fn initSingleSaveIdInstances(self: *Preprocessor) !std.ArrayList([]const u8) {
    var single_save_id_instances = std.ArrayList([]const u8).init(self.allocator);
    outer: for (self.id_instances.items, 0..) |id_instance, id_instance_index| {
        _ = id_instance.inside_save orelse continue;

        for (self.id_instances.items, 0..) |inner_id_instance, inner_id_instance_index| {
            if (id_instance_index != inner_id_instance_index) {
                if (std.mem.eql(u8, id_instance.name, inner_id_instance.name) and id_instance.inside_save != inner_id_instance.inside_save) {
                    continue :outer;
                }
            }
        }

        for (single_save_id_instances.items) |single_save_id_instance| {
            if (std.mem.eql(u8, single_save_id_instance, id_instance.name)) {
                continue :outer;
            }
        }

        try single_save_id_instances.append(id_instance.name);
    }

    return single_save_id_instances;
}

// pub fn initForLoopAssociatedActions(self: *Preprocessor) !std.ArrayList(AssociatedForLoop) {
//     var for_loop_associated_actions = std.ArrayList(AssociatedForLoop).init(self.allocator);

//     for (self.for_loop_scans.items) |for_loop_scan| {
//         for (self.action_scans.items) |action_scan| {
//             for (action_scan.rule_heads.items) |action_scan_rule_head| {
//                 if (std.mem.eql(u8, action_scan_rule_head, for_loop_scan.rule_head)) {
//                     try for_loop_associated_actions.append(.{
//                         .action = action_scan.action,
//                         .for_expr = for_loop_scan.for_expr,
//                     });
//                 }
//             }
//         }
//     }

//     return for_loop_associated_actions;
// }

pub fn createDeclaration(variant: DeclarationVariant, namespace: Namespace, name: Terminal(V.IDENTIFIER)) !Declaration {
    var hasher = std.hash.XxHash3.init(namespace.hash);
    hasher.update(name.term_value.?);

    return .{
        .qualified_hash = hasher.final(),
        .namespace = namespace,
        .name = name.term_value.?,
        .location = name.location,
        .variant = variant,
    };
}

pub const ResolvedIdent = struct {
    importer_namespace: Namespace,
    resolved_namespace: Namespace,
    ident: NameAndLocation,
};

pub fn resolvedIdent(self: *Preprocessor, importer_namespace: Namespace, namespaced_ident: expr.NamespacedIdentifier) !ResolvedIdent {
    const items = namespaced_ident.sep_items;
    if (items.len == 1) {
        return .{
            .importer_namespace = importer_namespace,
            .resolved_namespace = importer_namespace,
            .ident = .{
                .name = items[0].term_value.?,
                .location = items[0].location,
            },
        };
    } else if (items.len == 2) {
        var found_import: ?NamespacedImport = null;
        for (self.imports.items) |inner_import| {
            if (std.mem.eql(u8, inner_import.value.name.term_value.?, items[0].term_value.?) and
                inner_import.namespace.hash == importer_namespace.hash)
            {
                found_import = inner_import;
            }
        }

        if (found_import) |inner_found_import| {
            return .{
                .importer_namespace = importer_namespace,
                .resolved_namespace = inner_found_import.import_namespace,
                .ident = .{
                    .name = items[1].term_value.?,
                    .location = items[1].location,
                },
            };
        } else {
            if (self.reporter) |reporter| {
                try reporter.preprocessorImportMissing(importer_namespace, items[0].term_value.?, items[0].location);
            }
            return error.PreprocessorImportMissing;
        }
    } else {
        if (self.reporter) |reporter| {
            try reporter.preprocessorMaxOneProperty(importer_namespace, Location.range(items[0].location, items[items.len - 1].location));
        }
        return error.PreprocessorMaxOneProperty;
    }
}

pub fn initDeclarations(self: *Preprocessor) !std.ArrayList(Declaration) {
    var declarations = std.ArrayList(Declaration).init(self.allocator);

    for (self.rules.items) |inner_rule| {
        try declarations.append(try createDeclaration(.{ .rule = inner_rule.value }, inner_rule.namespace, inner_rule.value.head.name));

        for (inner_rule.value.body.sep_items) |body_clause| {
            const namespaced_ident = body_clause.namespaced_ident;
            const items = namespaced_ident.sep_items;
            const resolved_ident = try self.resolvedIdent(inner_rule.namespace, namespaced_ident);
            try declarations.append(try createDeclaration(.{ .body_clause = body_clause }, resolved_ident.resolved_namespace, items[items.len - 1]));
        }
    }

    for (self.imports.items) |inner_import| {
        try declarations.append(try createDeclaration(.{ .import = inner_import.value }, inner_import.namespace, inner_import.value.name));
    }

    for (self.functions.items) |inner_import| {
        try declarations.append(try createDeclaration(.{ .function = inner_import.value }, inner_import.namespace, inner_import.value.name));
    }

    for (self.templates.items) |inner_import| {
        try declarations.append(try createDeclaration(.{ .template = inner_import.value }, inner_import.namespace, inner_import.value.name));
    }

    return declarations;
}

pub fn init(allocator: std.mem.Allocator, items: std.ArrayList(Importer.ImportedItem), reporter: ?*Reporter, migrator: *Migrator) !*Preprocessor {
    const preprocessor = try allocator.create(Preprocessor);

    var rules = std.ArrayList(Namespaced(rule.Rule)).init(allocator);
    var templates = std.ArrayList(Namespaced(template.Template)).init(allocator);
    var functions = std.ArrayList(Namespaced(function.Function)).init(allocator);
    var imports = std.ArrayList(NamespacedImport).init(allocator);
    var tests = std.ArrayList(Namespaced(Test)).init(allocator);

    for (items.items) |item| {
        switch (item.item) {
            .function => |inner_function| {
                try functions.append(.{ .value = inner_function, .namespace = item.namespace });
            },
            .import => |inner_import| {
                try imports.append(.{ .value = inner_import, .namespace = item.namespace, .import_namespace = item.import_namespace.? });
            },
            .migrations => |migrations| {
                // TODO validate migrations
                _ = migrations;
            },
            .test_variant => |inner_test| {
                try tests.append(.{ .value = inner_test, .namespace = item.namespace });
            },
            .rule => |inner_rule| {
                try rules.append(.{ .value = inner_rule, .namespace = item.namespace });
            },
            .template => |inner_template| {
                try templates.append(.{ .value = inner_template, .namespace = item.namespace });
            },
        }
    }

    preprocessor.* = .{
        .allocator = allocator,
        .rules = rules,
        .templates = templates,
        .functions = functions,
        .imports = imports,
        .tests = tests,
        .reporter = reporter,
        .migrator = migrator,
        .builtin_functions = try BuiltinFunctions.init(allocator),
        .body_clauses = try initBodyClauses(allocator, rules),
        .check_body_fields = undefined,
        .id_instances = std.ArrayList(IdInstanceScan).init(allocator),
        .single_save_id_instances = undefined,
        // .for_loop_associated_actions = undefined,
        .for_loop_scans = std.ArrayList(ForLoopScan).init(allocator),
        .action_scans = std.ArrayList(ActionScan).init(allocator),
        .inside_save = null,
        .declarations = undefined,
        .head_rule_fields = undefined,
    };

    preprocessor.declarations = try preprocessor.initDeclarations();
    preprocessor.check_body_fields = try preprocessor.initCheckBodyFields(rules);

    try preprocessor.validateDeclarations();
    try preprocessor.validateFunctions();
    preprocessor.head_rule_fields = try preprocessor.validateRules();
    try preprocessor.validateTests();
    try preprocessor.validateTemplates();

    preprocessor.single_save_id_instances = try preprocessor.initSingleSaveIdInstances();
    // preprocessor.for_loop_associated_actions = try preprocessor.initForLoopAssociatedActions();

    // _ = pretty.print(allocator, preprocessor.for_loop_associated_actions, .{ .ptr_deref = false }) catch unreachable;

    return preprocessor;
}
