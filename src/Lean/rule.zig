const std = @import("std");
const testing = std.testing;
const Lean = @import("../Lean.zig");
const LField = Lean.LField;
const Syntax = @import("../Syntax.zig");
const Parser = @import("../Parser.zig");
const Token = @import("../Token.zig");
const Terminal = Parser.Terminal;
const V = Token.Variant;
const rule = @import("../Syntax/rule.zig");

pub const HeadClause = struct {
    name: LField,
    attributes: []LField,
};

pub const BodyAttribute = struct {
    primary_key: bool,
    name: LField,
    ty: LField,
};

pub const BodyClause = struct {
    name: LField,
    attributes: []BodyAttribute,
};

pub const Rule = struct {
    head: HeadClause,
    body: []BodyClause,
};

pub fn fromSyntax(allocator: std.mem.Allocator, syn_rule: rule.Rule) Rule {
    const head = syn_rule.loc_value.head;
    const head_name = head.loc_value.name;

    const syn_head_attributes = Lean.flatten(allocator, Terminal(V.IDENTIFIER), head.loc_value.attributes);
    var head_attributes = std.ArrayList(LField).init(allocator);
    for (syn_head_attributes.items) |syn_head_attribute| {
        _ = head_attributes.append(.{
            .loc_value = syn_head_attribute.loc_value.term_value.?,
            .location = syn_head_attribute.location,
        }) catch unreachable;
    }

    const head_clause = .{
        .name = .{
            .loc_value = head_name.loc_value.term_value.?,
            .location = head_name.location,
        },
        .attributes = head_attributes.items,
    };

    const syn_body_clauses = Lean.flatten(allocator, rule.BodyClause, syn_rule.loc_value.body);
    var body_clauses = std.ArrayList(BodyClause).init(allocator);

    for (syn_body_clauses.items) |syn_body_clause| {
        const name = syn_body_clause.loc_value.name;
        const syn_body_attributes = Lean.flatten(allocator, rule.BodyAttribute, syn_body_clause.loc_value.attributes);
        var body_attributes = std.ArrayList(BodyAttribute).init(allocator);

        for (syn_body_attributes.items) |syn_body_attribute| {
            var primary_key = false;
            const body_attribute_name = syn_body_attribute.loc_value.name;
            const body_attribute_ty = syn_body_attribute.loc_value.ty;
            
            switch(syn_body_attribute.loc_value.primary_key.loc_value) {
                .some => {
                    primary_key = true;
                },
                else => {},
            }

            _ = body_attributes.append(.{
                .primary_key = primary_key,
                .name = .{
                    .loc_value = body_attribute_name.loc_value.term_value.?,
                    .location = body_attribute_name.location,
                },
                .ty = .{
                    .loc_value = body_attribute_ty.loc_value.term_value.?,
                    .location = body_attribute_ty.location,
                },
            }) catch unreachable;
        }
        
        _ = body_clauses.append(.{
            .name = .{
                .loc_value = name.loc_value.term_value.?,
                .location = name.location,
            },
            .attributes = undefined,
        }) catch unreachable;
    }

    return .{
        .head = head_clause,
        .body = body_clauses.items,
    };
}
