const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const RenderContext = @import("./RenderContext.zig");
const Derive = @import("./Derive.zig");
const Location = @import("./Location.zig");
const pretty = @import("pretty");

pub const EvalError = struct {
    message: []const u8,
    position: Location,
};

pub fn addFactsFromSaves(render_context: *RenderContext, var_context: u32, input_value: []const u8, save_expr: expr.SaveExpr) ?EvalError {
    const underscore_value = .{ .name = "_value", .value = .{ .string = input_value } };
    const context_with_value = render_context.addVariablesToContext(&.{underscore_value}, var_context);
    _ = context_with_value;

    // _ = save_expr;
    // try pretty.print(std.heap.page_allocator, save_expr, .{});
    for (save_expr.ptr.sep_items) |save| {
        switch (save) {
            .query => |query| {
                _ = query;
            },
            .value => |value| {
                // TODO handle 'as'
                switch (value.value) {
                    .non_quote_value => |non_quote_value| {
                        const property = non_quote_value.property.sep_items;
                        if (property.len == 1) {
                            const rule = property[0];
                            std.debug.print("rule: {}\n", .{rule});
                        }
                    },
                    .quote => {},
                }
            },
        }
    }

    return null;
    // render_context.derive.addFact( // TODO
}
