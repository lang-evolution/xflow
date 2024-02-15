const std = @import("std");
const testing = std.testing;

flat_types: []const FlatType = &.{},

const FlatType = struct {
    parent: type,
    inner_type: type,
};

const RecursiveLOC = @This();

fn flatten_types(comptime self: *RecursiveLOC, comptime T: type) void {
    comptime {
        for (self.flat_types) |flat_type| {
            if (flat_type.parent == T) {
                return;
            }
        }

        switch (@typeInfo(T)) {
            .Struct => |str| {
                for (str.fields) |field| {
                    const new_types: []const FlatType = &.{.{ .parent = T, .inner_type = field.type }};
                    self.flat_types = self.flat_types ++ new_types;
                    self.flatten_types(field.type);
                }
            },
            .Union => |uni| {
                for (uni.fields) |field| {
                    const new_types: []const FlatType = &.{.{ .parent = T, .inner_type = field.type }};
                    self.flat_types = self.flat_types ++ new_types;
                    self.flatten_types(field.type);
                }
            },
            .Pointer => |ptr| {
                const new_types: []const FlatType = &.{.{ .parent = T, .inner_type = ptr.child }};
                self.flat_types = self.flat_types ++ new_types;
                self.flatten_types(ptr.child);
            },
            else => {},
        }
    }
}

fn reconstruct_types(comptime self: *RecursiveLOC) type {
    comptime {
        for (self.flat_types) |flat_type| {
           @compileLog(flat_type); 
        }
    }
}

pub fn apply(comptime T: type) type {
    return T;
}

const C = union(enum) {
    start: u64,
    end: *const C,
};

test {
    comptime {
        var recursive_loc = RecursiveLOC{};
        recursive_loc.flatten_types(C);
        _ = recursive_loc.reconstruct_types();
        // @compileLog(recursive_loc.flat_types);
    }
}
