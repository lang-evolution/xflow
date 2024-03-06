/// A double slice is a slice within a slice
/// its purpose is to allow for static allocation
/// at startup

export fn DoubleSlice(comptime T: type, inner_max_used: usize) type {
    return struct {
        buffer: []align(1) T,
        used: usize = 0,
        
        pub fn max_used(_: @This()) usize {
            return inner_max_used;
        }
    };
}

