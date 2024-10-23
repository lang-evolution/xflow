const std = @import("std");
const Token = @import("./Token.zig");
const Parser = @import("./Parser.zig");
const Location = @import("./Location.zig");
const Terminal = Parser.Terminal;
const V = Token.Variant;
pub const LexicalError = @import("./LexicalError.zig");
const concat = std.mem.concat;
const allocPrint = std.fmt.allocPrint;
const Chameleon = @import("chameleon").Chameleon;
const Preprocessor = @import("./Preprocessor.zig");
const Namespace = Preprocessor.Namespace;
const Declaration = Preprocessor.Declaration;
const NameAndLocation = Preprocessor.NameAndLocation;

const Reporter = @This();

allocator: std.mem.Allocator,

pub fn init(allocator: std.mem.Allocator) !*Reporter {
    const reporter = try allocator.create(Reporter);
    reporter.* = .{ .allocator = allocator };
    return reporter;
}

pub fn reportAtLocation(self: *Reporter, file: Namespace, message: []const u8, location: Location) !void {
    comptime var cham = Chameleon.init(.Auto);
    const location_error = try allocPrint(self.allocator, "{s}:{}:{}:", .{ file.rel_path, location.line_start + 1, location.column_start + 1 });

    var lines = std.mem.splitSequence(u8, file.src, "\n");
    var line_index: usize = 0;
    var line_contents: []const u8 = "";
    var line_target: []u8 = undefined;

    while (lines.next()) |line| {
        if (line_index == location.line_start) {
            line_contents = line;

            line_target = try self.allocator.alloc(u8, line.len);
            for (0..line.len) |target_index| {
                if (target_index == location.column_start) {
                    line_target[target_index] = '^';
                } else if (location.column_start < target_index and target_index < location.column_end) {
                    line_target[target_index] = '~';
                } else {
                    line_target[target_index] = ' ';
                }
            }

            break;
        }
        line_index += 1;
    }

    std.debug.print(
        cham.bold().fmt("{s}") ++ cham.bold().red().fmt(" error: ") ++ cham.bold().fmt("{s}") ++ "\n{s}\n" ++ cham.green().fmt("{s}\n"),
        .{ location_error, message, line_contents, line_target },
    );
}

pub fn scannerLexicalErrors(self: *Reporter, file: Namespace, errors: std.ArrayList(LexicalError)) !void {
    for (errors.items) |err| {
        try self.reportAtLocation(file, try allocPrint(self.allocator, "unexpected char: {c}", .{err.invalid_char}), err.location);
    }
}

pub fn parseOpenCloseMismatch(self: *Reporter, file: Namespace, opening_tag_name: []const u8, opening_tag_location: Location, closing_tag_name: []const u8, closing_tag_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "{s} - opening tag", .{opening_tag_name}), opening_tag_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "{s} - mismatching closing tag", .{closing_tag_name}), closing_tag_location);
}

pub fn preprocessorInvalidClauseType(self: *Reporter, file: Namespace, ty: Terminal(V.IDENTIFIER), valid_types: []const u8) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "type '{s}' is not valid - only {s} are valid types", .{ ty.term_value.?, valid_types }), ty.location);
}

pub fn preprocessorFieldLenMismatch(self: *Reporter, file0: Namespace, file1: Namespace, location0: Location, clause0_len: usize, location1: Location, clause1_len: usize) !void {
    try self.reportAtLocation(file0, try allocPrint(self.allocator, "clause has length {} here ", .{clause0_len}), location0);
    try self.reportAtLocation(file1, try allocPrint(self.allocator, "but length {} here", .{clause1_len}), location1);
}

pub fn preprocessorIndexedFieldTypeMismatch(self: *Reporter, file: Namespace, field_index: usize, ty0: NameAndLocation, ty1: NameAndLocation) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "field {} has type {s} here", .{ field_index + 1, ty0.name }), ty0.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but type {s} here", .{ty1.name}), ty1.location);
}

pub fn preprocessorNamedFieldTypeMismatch(self: *Reporter, file: Namespace, field_index: usize, ty0: NameAndLocation, ty1: NameAndLocation) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "field {} has type {s} here", .{ field_index + 1, ty0.name }), ty0.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but type {s} here", .{ty1.name}), ty1.location);
}

pub fn preprocessorIndexedFieldPrimarinessMismatch(self: *Reporter, file: Namespace, field_index: usize, other_field_location: Location, at_sign: Terminal(V.AT)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "field {} is declared primary here", .{field_index + 1}), at_sign.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but is not primary here", .{}), other_field_location);
}

pub fn preprocessorNamedFieldPrimarinessMismatch(self: *Reporter, file: Namespace, field_index: usize, other_field_location: Location, at_sign: Terminal(V.AT)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "field {} is declared primary here", .{field_index + 1}), other_field_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but is not primary here", .{}), at_sign.location);
}

pub fn preprocessorUndeclaredAttribute(self: *Reporter, file: Namespace, attribute: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "attribute {s} is not declared in a body clause", .{attribute.term_value.?}), attribute.location);
}

// pub fn preprocessorInvalidType(self: *Reporter, file: Namespace, location: Location) !void {
//     try self.reportAtLocation(file, try allocPrint(self.allocator, "type must be 'Bool', 'Int', 'Float', 'String', 'Void', 'Id', 'Session', 'HTML' or <HeadClause>.Item", .{}), location);
// }

pub fn preprocessorInvalidType(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "type must be 'Bool', 'Int', 'Float', 'String', 'Void', 'Id', 'Session' or 'HTML'", .{}), location);
}

pub fn preprocessorInvalidItemType(self: *Reporter, file: Namespace, location: Location, valid_item_types: []const []const u8) !void {
    const valid_types = try std.mem.join(self.allocator, ", ", valid_item_types);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "<HeadClause>.Item type must have a <HeadClause> that is one of: {s}", .{valid_types}), location);
}

pub fn preprocessorDuplicateTemplateName(self: *Reporter, file: Namespace, name: Terminal(V.IDENTIFIER), other_name: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template '{s}' is declared here", .{name.term_value.?}), name.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but then again here", .{}), other_name.location);
}

pub fn preprocessorDuplicateTemplateArg(self: *Reporter, file: Namespace, arg: Terminal(V.IDENTIFIER), other_arg: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "argument '{s}' is declared here", .{arg.term_value.?}), arg.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "but then again here", .{}), other_arg.location);
}

pub fn preprocessorUndeclaredSingleVar(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "undefined variable", .{}), location);
}

pub fn preprocessorMaxOneProperty(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "more than one sub-property is not supported", .{}), location);
}

pub fn preprocessorInvalidPropType(self: *Reporter, file: Namespace, ty_name: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "type '{s}' has no properties", .{ty_name}), location);
}

pub fn preprocessorInvalidRulePropType(self: *Reporter, file: Namespace, ty: Terminal(V.IDENTIFIER), property: Terminal(V.IDENTIFIER), valid_item_properties: []const []const u8) !void {
    const valid_types = try std.mem.join(self.allocator, ", ", valid_item_properties);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "invalid property '{s}' - type '{s}' has propertie(s): {s}", .{ property.term_value.?, ty.term_value.?, valid_types }), property.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "type '{s}' was defined here", .{ty.term_value.?}), ty.location);
}

pub fn preprocessorInvalidDeclarationName(self: *Reporter, file: Namespace, variant: []const u8, name: Terminal(V.IDENTIFIER), rel_path: []const u8) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "{s} '{s}' is not defined in file {s}", .{ variant, name.term_value.?, rel_path }), name.location);
}

pub fn preprocessorNonExistantQueryProp(self: *Reporter, file: Namespace, rule_head: NameAndLocation, query_head: Terminal(V.IDENTIFIER), valid_attribute_names: []const []const u8) !void {
    const valid_attribute_names_combined = try std.mem.join(self.allocator, ", ", valid_attribute_names);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "rule head '{s}' does not have attribute '{s}' - attribute must be one of: {s}", .{ rule_head.name, query_head.term_value.?, valid_attribute_names_combined }), query_head.location);
}

pub fn preprocessorWrongQueryPropType(self: *Reporter, file: Namespace, wrong_type: []const u8, correct_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "value has type '{s}' but it should have type '{s}'", .{ wrong_type, correct_type }), location);
}

pub fn preprocessorInvalidQueryPropType(self: *Reporter, file: Namespace, rule_name: []const u8, inner_valid_ty: []const u8, valid_attribute_names: []const []const u8, location: Location) !void {
    const valid_attribute_names_combined = try std.mem.join(self.allocator, ", ", valid_attribute_names);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "type '{s}' does not have attribute '{s}' - attribute must be one of: {s}", .{ rule_name, inner_valid_ty, valid_attribute_names_combined }), location);
}

pub fn preprocessorDeleteInvalidType(self: *Reporter, file: Namespace, actual_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "found type '{s}', expected type <HeadClause>.Item", .{actual_type}), location);
}

pub fn preprocessorInvalidBodyClause(self: *Reporter, file: Namespace, var_name: Terminal(V.IDENTIFIER), valid_clause_names: []const []const u8) !void {
    const valid_clause_names_combined = try std.mem.join(self.allocator, ", ", valid_clause_names);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "invalid body clause '{s}' - body clause must be one of: {s}", .{ var_name.term_value.?, valid_clause_names_combined }), var_name.location);
}

pub fn preprocessorNonMatchingBodyClause(self: *Reporter, file: Namespace, rule: NameAndLocation, var_name: Terminal(V.IDENTIFIER), valid_clause_names: []const []const u8) !void {
    const valid_clause_names_combined = try std.mem.join(self.allocator, ", ", valid_clause_names);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "rule '{s}' does not have body clause '{s}' - body clause must be one of: {s}", .{ rule.name, var_name.term_value.?, valid_clause_names_combined }), var_name.location);
    try self.reportAtLocation(file, "rule was referenced here", rule.location);
}

pub fn preprocessorClauseLenMismatch(self: *Reporter, file: Namespace, variant: []const u8, clause: NameAndLocation, expected_len: usize, actual_len: usize) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "{s} '{s}' needs {} param(s), but was given {}", .{ variant, clause.name, expected_len, actual_len }), clause.location);
}

pub fn preprocessorUndeclaredTemplateName(self: *Reporter, file: Namespace, template_ref: Terminal(V.TEMPLATE_REF), valid_template_names: []const []const u8) !void {
    const valid_template_names_combined = try std.mem.join(self.allocator, ", ", valid_template_names);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template '{s}' is not declared - template must be one of: {s}", .{ template_ref.term_value.?, valid_template_names_combined }), template_ref.location);
}

pub fn preprocessorTemplateMissingChildrenArg(self: *Reporter, file: Namespace, template_ref: NameAndLocation, template_args_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template missing 'children: HTML' as its first arg", .{}), template_args_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "or convert this template call to immediate closing in the format '<.{s} ... />'", .{template_ref.name}), template_ref.location);
}

pub fn preprocessorDelayedTemplateArgLenMismatch(self: *Reporter, file: Namespace, template_call: NameAndLocation, expected_len: usize, actual_len: usize, template_args_location: Location, template_call_args_location: Location) !void {
    const template_name = template_call.name;
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template call '{s}' needs {} params, but was given {}\n(note: for elements in the format '<.{s} ..>..<.{s}/>' the template definition has additional implicit first 'children: HTML' arg)", .{ template_name, expected_len, actual_len, template_name, template_name }), template_call_args_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template '{s}' args are defined here", .{template_name}), template_args_location);
}

pub fn preprocessorImmediateTemplateArgLenMismatch(self: *Reporter, file: Namespace, template_call: NameAndLocation, expected_len: usize, actual_len: usize, template_args_location: Location, template_call_args_location: Location) !void {
    const template_name = template_call.name;
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template call '{s}' needs {} params, but was given {}", .{ template_name, expected_len, actual_len }), template_call_args_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "template '{s}' args are defined here", .{template_name}), template_args_location);
}

pub fn preprocessorDuplicateAttribute(self: *Reporter, file: Namespace, attr_name: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "duplicate conflicting '.{s}' attribute", .{attr_name}), location);
}

pub fn preprocessorBindAndFor(self: *Reporter, file: Namespace, for_location: Location, bind_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "conflicting '.for' attribute", .{}), for_location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "conflicting '.bind' attribute", .{}), bind_location);
}

pub fn preprocessorBindWithChildren(self: *Reporter, file: Namespace, bind_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "'.bind' attribute conflicts with element's children", .{}), bind_location);
}

pub fn preprocessorDuplicateBodyClause(self: *Reporter, file: Namespace, location0: Location, location1: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "duplicate body clause in the same rule", .{}), location0);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "duplicate here", .{}), location1);
}

pub fn preprocessorWrongReturnType(self: *Reporter, file: Namespace, wrong_type: []const u8, correct_type: []const u8, return_location: Location, return_ty_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "return value has type '{s}' but it should have type '{s}'", .{ wrong_type, correct_type }), return_location);

    try self.reportAtLocation(file, try allocPrint(self.allocator, "return type was defined here", .{}), return_ty_location);
}

pub fn preprocessorIfStatementValueNotBool(self: *Reporter, file: Namespace, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "if statements can only accept 'Bool' types but a '{s}' type was found", .{wrong_type}), location);
}

pub fn preprocessorAssignNotMatchingType(self: *Reporter, file: Namespace, correct_type: []const u8, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "assigned value should have type '{s}' instead of '{s}'", .{ correct_type, wrong_type }), location);
}

pub fn preprocessorIdentifierIsNotMutable(self: *Reporter, file: Namespace, identifier_name: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "identifier '{s}' is not mutable", .{identifier_name}), location);
}

pub fn preprocessorExistingAssignNotMatchingType(self: *Reporter, file: Namespace, correct_type: []const u8, location: Location, variable_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "assigned value should have type '{s}'", .{correct_type}), location);

    try self.reportAtLocation(file, try allocPrint(self.allocator, "variable was defined here", .{}), variable_location);
}

pub fn preprocessorVariableNotDefined(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "undefined variable (variable needs to be initialized with 'var ..')", .{}), location);
}

pub fn preprocessorUnsupportedMathOp(self: *Reporter, file: Namespace, operation_name: []const u8, first_type: []const u8, second_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "cannot {s} two values of type '{s}' and '{s}'", .{ operation_name, first_type, second_type }), location);
}

pub fn preprocessorMissingPrimaryKey(self: *Reporter, file: Namespace, rule_head: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "rule '{s}' is missing a primary key in a body clause (add '@' to a field)", .{rule_head.term_value.?}), rule_head.location);
}

pub fn preprocessorDuplicateRuleName(self: *Reporter, file: Namespace, location0: Location, location1: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "rule was define twice: once here ", .{}), location0);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "and again here", .{}), location1);
}

pub fn preprocessorConflictingDeclarations(self: *Reporter, file: Namespace, declaration0: Declaration, declaration1: Declaration) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "declaration '{s}' conflicts with", .{declaration0.name}), declaration0.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "this other '{s}' declaration", .{declaration1.name}), declaration1.location);
}

pub fn preprocessorImportMissing(self: *Reporter, file: Namespace, namespace: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "namespace '{s}' has not been imported", .{namespace}), location);
}

pub fn preprocessorImportDoesNotContainFunction(self: *Reporter, file: Namespace, import: Terminal(V.IDENTIFIER), function: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "namespace '{s}' does not define function '{s}'", .{ import.term_value.?, function.term_value.? }), Location.range(import.location, function.location));
}

pub fn preprocessorCurrentNamespaceDoesNotContainFunction(self: *Reporter, file: Namespace, function: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "current namespace does not define function '{s}'", .{function.term_value.?}), function.location);
}

pub fn preprocessorWrongArity(self: *Reporter, use_file: Namespace, def_file: Namespace, function_use: NameAndLocation, function_def: Terminal(V.IDENTIFIER), expected_arg_count: usize, actual_arg_count: usize) !void {
    try self.reportAtLocation(use_file, try allocPrint(self.allocator, "function '{s}' needs {} argument(s) but was given {}", .{ function_use.name, expected_arg_count, actual_arg_count }), function_use.location);
    try self.reportAtLocation(def_file, try allocPrint(self.allocator, "function '{s}' was defined here", .{function_def.term_value.?}), function_def.location);
}

pub fn preprocessorWrongArgType(self: *Reporter, use_file: Namespace, def_file: Namespace, expected_type: []const u8, actual_type: []const u8, called_with_location: Location, arg_location: Location) !void {
    try self.reportAtLocation(use_file, try allocPrint(self.allocator, "arg should have type '{s}' but it has type '{s}'", .{ expected_type, actual_type }), called_with_location);
    try self.reportAtLocation(def_file, try allocPrint(self.allocator, "arg was defined here", .{}), arg_location);
}

pub fn preprocessorMissingReturn(self: *Reporter, file: Namespace, function_name: Terminal(V.IDENTIFIER), return_ty_str: []const u8) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "function '{s}' with non 'Void' return type '{s}' does not return on all branches", .{ function_name.term_value.?, return_ty_str }), function_name.location);
}

pub fn preprocessorWrongDeclarationType(self: *Reporter, file: Namespace, expected_variant: []const u8, actual_variant: []const u8, name: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "expected declaration '{s}' to be a {s} but it is a {s}", .{ name.term_value.?, expected_variant, actual_variant }), name.location);
}

pub fn preprocessorValueDoesNotFitContext(self: *Reporter, file: Namespace, value_ty: []const u8, context: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "{s} type is not valid in a {s} context", .{ value_ty, context }), location);
}

pub fn preprocessorWrongQueryTestType(self: *Reporter, use_file: Namespace, def_file: Namespace, variant: []const u8, wrong_type: []const u8, correct_type: []const u8, use_location: Location, def_location: Location) !void {
    try self.reportAtLocation(use_file, try allocPrint(self.allocator, "value has type '{s}' but it should have type '{s}'", .{ wrong_type, correct_type }), use_location);
    try self.reportAtLocation(def_file, try allocPrint(self.allocator, "{s} was defined here", .{ variant }), def_location);
}

pub fn preprocessorInvalidBuiltin(self: *Reporter, file: Namespace, function: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "'{s}' is not a valid builtin function", .{ function.term_value.? }), function.location);
}

pub fn preprocessorBuiltinWrongArity(self: *Reporter, file: Namespace, function_use: Terminal(V.IDENTIFIER), expected_arg_count: usize, actual_arg_count: usize) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "builtin function '{s}' needs {} argument(s) but was given {}", .{ function_use.term_value.?, expected_arg_count, actual_arg_count }), function_use.location);
}

pub fn preprocessorBuiltinWrongArgType(self: *Reporter, file: Namespace, expected_type: []const u8, actual_type: []const u8, called_with_location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "arg should have type '{s}' but it has type '{s}'", .{ expected_type, actual_type }), called_with_location);
}

pub fn preprocessorVariableShadows(self: *Reporter, file: Namespace, variable: Terminal(V.IDENTIFIER), shadowed: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "variable declaration '{s}' is shadowed by", .{ variable.term_value.? }), variable.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "equivalent variable declaration '{s}' here", .{ shadowed.term_value.? }), shadowed.location);
}

pub fn preprocessorNonBooleanNot(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "not '!' can only be applied to booleans", .{}), location);
}

pub fn builtinExpectNotValidOutsideTest(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "expect statements are not valid outside of tests", .{}), location);
}

pub fn preprocessorBuiltinExpectOutsideTest(self: *Reporter, file: Namespace, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "expect statements are not valid outside of tests", .{}), location);
}

pub fn preprocessorSortItemNotInt(self: *Reporter, file: Namespace, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "sort field selector must be of type 'Int' or 'String' - found '{s}'", .{wrong_type}), location);
}

pub fn preprocessorSortDirectionNotBool(self: *Reporter, file: Namespace, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "sort direction selector must be of type 'Bool' - found '{s}'", .{wrong_type}), location);
}

pub fn preprocessorPageIndexNotInt(self: *Reporter, file: Namespace, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "page index selector must be of type 'Int' - found '{s}'", .{wrong_type}), location);
}

pub fn preprocessorPageSizeNotInt(self: *Reporter, file: Namespace, wrong_type: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "page size selector must be of type 'Int' - found '{s}'", .{wrong_type}), location);
}

pub fn preprocessorQueryTestMultipleRules(self: *Reporter, file: Namespace, rule0: NameAndLocation, rule1: NameAndLocation) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "only one rule is allowed per test: rule '{s}'", .{rule0.name}), rule0.location);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "conflicts with rule '{s}'", .{rule1.name}), rule1.location);
}

pub fn preprocessorNestedAccumulator(self: *Reporter, file: Namespace, var_loc0: Location, var_loc1: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "conflicting acc_* variables:", .{}), var_loc0);
    try self.reportAtLocation(file, try allocPrint(self.allocator, "conflicts with", .{}), var_loc1);
}

pub fn preprocessorInvalidBodyClauseImport(self: *Reporter, file: Namespace, body_clause: Terminal(V.IDENTIFIER), import: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "body clause '{s}' does not exist on import '{s}'", .{ body_clause.term_value.?, import.term_value.? }), body_clause.location);
}

pub fn preprocessorWrongReducerArgCount(self: *Reporter, ref_file: Namespace, decl_file: Namespace, func_ref: NameAndLocation, arg_count: usize, func_decl: Location) !void {
    try self.reportAtLocation(ref_file, try allocPrint(self.allocator, "'reduce'd function always takes exactly 3 arguments - here it got {}", .{ arg_count }), func_ref.location);
    try self.reportAtLocation(decl_file, try allocPrint(self.allocator, "function '{s}' was defined here", .{ func_ref.name }), func_decl);
}

pub fn preprocessorReducerFirstTypeMismatch(self: *Reporter, ref_file: Namespace, decl_file: Namespace, func_ref: NameAndLocation, first_arg_ty: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(ref_file, try allocPrint(self.allocator, "function '{s}' was called in 'reduce' here", .{func_ref.name}), func_ref.location);
    try self.reportAtLocation(decl_file, try allocPrint(self.allocator, "first argument type of a 'reduce'd function needs to be 'Bool'", .{}), first_arg_ty.location);
}

pub fn preprocessorReducerSecondTypeMismatch(self: *Reporter, ref_file: Namespace, decl_file: Namespace, func_ref: NameAndLocation, second_arg_ty: Terminal(V.IDENTIFIER), return_ty: Terminal(V.IDENTIFIER)) !void {
    try self.reportAtLocation(ref_file, try allocPrint(self.allocator, "function '{s}' was called in 'reduce' here", .{func_ref.name}), func_ref.location);
    
    try self.reportAtLocation(decl_file, try allocPrint(self.allocator, "second argument type of a 'reduce'd function needs to match the", .{}), second_arg_ty.location);
    try self.reportAtLocation(decl_file, try allocPrint(self.allocator, "returned argument type", .{}), return_ty.location);
}

pub fn preprocessorReducerThirdTypeMismatch(self: *Reporter, ref_file: Namespace, decl_file: Namespace, func_ref: NameAndLocation, def_third_arg_ty: Terminal(V.IDENTIFIER), ref_third_arg_ty_name: []const u8, def_third_arg_ty_name: []const u8) !void {
    try self.reportAtLocation(ref_file, try allocPrint(self.allocator, "body property '{s}' was referenced in 'reduce' here and has type '{s}'", .{func_ref.name, ref_third_arg_ty_name}), func_ref.location);
    
    try self.reportAtLocation(decl_file, try allocPrint(self.allocator, "however third argument type of the 'reduce'd function has type '{s}'", .{def_third_arg_ty_name}), def_third_arg_ty.location);
}

pub fn preprocessorReducerInitTypeMismatch(self: *Reporter, namespace: Namespace, body_property_name_and_location: NameAndLocation, body_property_type: []const u8, init_value_location: Location, init_value_type: []const u8) !void {
    try self.reportAtLocation(namespace, try allocPrint(self.allocator, "body property '{s}' was referenced in 'reduce' here and has type '{s}'", .{body_property_name_and_location.name, body_property_type}), body_property_name_and_location.location);
    try self.reportAtLocation(namespace, try allocPrint(self.allocator, "however third argument type of 'reduce' has type '{s}'", .{init_value_type}),  init_value_location);
}

pub fn testFailedName(self: *Reporter, file: Namespace, name: Terminal(V.QUOTED_TEXT)) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "test '{s}' failed", .{name.term_value.?}), name.location);
}

pub fn testFailedExpect(self: *Reporter, file: Namespace, location: Location, actual: []const u8, expected: []const u8) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "expected '{s}' to equal '{s}'", .{actual, expected}), location);
}

pub fn queryTestWrongResult(self: *Reporter, file: Namespace, actual: []const u8, expected: []const u8, location: Location) !void {
    try self.reportAtLocation(file, try allocPrint(self.allocator, "query test result\nexpected:\n{s}\nto equal:\n{s}", .{actual, expected}), location);
}

pub fn parseFailures(self: *Reporter, file: Namespace, failure_options: Parser.FailureOptions) !void {
    if (failure_options.found) |found| {
        const location = found.location;
        var found_var = Token.stringify(found.variant);

        if (found_var.len <= 2) {
            found_var = try concat(self.allocator, u8, &.{ "'", found_var, "'" });
        }

        var expected_message: []const u8 = "";

        for (failure_options.expected.items, 0..) |expected_var, expected_var_index| {
            var stringified_var = Token.stringify(expected_var);

            if (stringified_var.len <= 2) {
                stringified_var = try concat(self.allocator, u8, &.{ "'", stringified_var, "'" });
            }

            if (expected_var_index == 0) {
                expected_message = try concat(self.allocator, u8, &.{ expected_message, stringified_var });
            } else {
                expected_message = try concat(self.allocator, u8, &.{ expected_message, " or ", stringified_var });
            }
        }

        try self.reportAtLocation(file, try allocPrint(self.allocator, "parser expected {s}, found {s}", .{ expected_message, found_var }), location);
    } else {
        std.debug.print("Strange parser error - no EOF given", .{});
    }
}
