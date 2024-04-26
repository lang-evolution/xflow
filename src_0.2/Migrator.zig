const std = @import("std");
const Preprocessor = @import("./Preprocessor.zig");
const BuiltinString = Preprocessor.BuiltinString;
const BuiltinValueType = Preprocessor.BuiltinValueType;
const max_fields = Preprocessor.max_fields;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

const Migrator = @This();

const max_body_clauses = 1024 * 4;
const BodyClauses = DoubleSlice(BodyClause, max_body_clauses);

body_clauses: BodyClauses,

pub const BodyClause = struct {
    namespace_abs_path: BuiltinString,
    name: BuiltinString,
    fields: [max_fields]BuiltinValueType,
    fields_used: u32,
    hash: u64,
};

pub fn init(allocator: std.mem.Allocator) !*Migrator {
    const migrator = try allocator.create(Migrator);
    migrator.* = .{
        .body_clauses = try BodyClauses.alloc(allocator),
    };
    return migrator;
}
