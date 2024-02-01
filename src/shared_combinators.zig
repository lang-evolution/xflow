const mecha = @import("mecha");

pub const valid_name = mecha.oneOf(.{
    mecha.ascii.alphanumeric,
    mecha.ascii.char('_'),
});

pub const ws = mecha.discard(mecha.ascii.whitespace.many(.{ .collect = false }));

pub const comma_surrounded_by_spaces = mecha.combine(.{
    ws,
    mecha.discard(mecha.ascii.char(',')),
    ws,
});

pub const tag_or_attribute = mecha.oneOf(.{
    mecha.ascii.alphanumeric,
    mecha.ascii.char('_'),
    mecha.ascii.char('-'),
}).many(.{});
