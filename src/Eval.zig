const std = @import("std");
const expr = @import("./Syntax/expr.zig");
const RenderContext = @import("./RenderContext.zig");
const Derive = @import("./Derive.zig");

pub fn addFactsFromSaves(render_context: *RenderContext, value: []const u8, save_expr: expr.SaveExpr) void {

    // for (save_expr.loc_value) |save| {
    //     _ = save;        
    // }
    _ =save_expr;
    
    _ = render_context;
    _ = value;
    
    // render_context.derive.addFact( // TODO 
}
