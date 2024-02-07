offset_start: u64,
offset_end: u64,

line_start: u64,
line_end: u64,

column_start: u64,
column_end: u64,

pub const zero: @This() = .{
    .offset_start = 0,
    .offset_end = 0,
    .line_start = 0,
    .line_end = 0,
    .column_start = 0,
    .column_end = 0,
};
