const std = @import("std");
const testing = std.testing;
const DoubleSlice = @import("./double_slice.zig").DoubleSlice;

pub fn factorial(n: u32) u32 {
    var result: u32 = 1;
    var i: u32 = 1;

    while (i <= n) : (i += 1)
        result *= i;

    return result;
}

pub fn Permutator(input_count: u32) type {
    return struct {
        pub const Inputs = DoubleSlice(u32, input_count);
        pub const Outputs = DoubleSlice(Inputs, factorial(Inputs.max_used));
        pub const StackState = Inputs;

        inputs: Inputs,
        outputs: Outputs,
        stack_state: StackState,

        // https://en.wikipedia.org/wiki/Heap%27s_algorithm
        pub fn permutations(self: *@This()) !void {
            for (0..self.inputs.buffer.len) |input_index| {
                self.stack_state.buffer[input_index] = 0;
            }

            try self.outputs.appendDoubleSlice(self.inputs);

            var i: u32 = 1;
            while (i < self.inputs.buffer.len) {
                if (self.stack_state.buffer[i] < i) {
                    if (i % 2 == 0) {
                        // swap
                        const tmp = self.inputs.buffer[0];
                        self.inputs.buffer[0] = self.inputs.buffer[i];
                        self.inputs.buffer[i] = tmp;
                    } else {
                        // swap
                        const tmp = self.inputs.buffer[self.stack_state.buffer[i]];
                        self.inputs.buffer[self.stack_state.buffer[i]] = self.inputs.buffer[i];
                        self.inputs.buffer[i] = tmp;
                    }
                    try self.outputs.appendDoubleSlice(self.inputs);
                    self.stack_state.buffer[i] += 1;
                    i = 1;
                } else {
                    self.stack_state.buffer[i] = 0;
                    i += 1;
                }
            }
        }

        pub fn init(alloc: std.mem.Allocator, inputs: Inputs) !@This() {
            const outputs = try Outputs.alloc(alloc);
            for (outputs.buffer) |*item| {
                item.* = try Inputs.alloc(alloc);
            }

            return .{
                .inputs = inputs,
                .outputs = outputs,
                .stack_state = try StackState.alloc(alloc),
            };
        }
    };
}

test "Permutations" {
    var arena = std.heap.ArenaAllocator.init(testing.allocator);
    const alloc = arena.allocator();
    defer arena.deinit();
    

    const Inputs = DoubleSlice(u32, 3);
    var inputs = try Inputs.alloc(alloc);
    try inputs.append(3);
    try inputs.append(2);
    try inputs.append(1);
    
    var permutator = try Permutator(Inputs.max_used).init(alloc, inputs);
    try permutator.permutations();

    for (permutator.outputs.slicedBuffer()) |output| {
        std.debug.print("output: {}\n", .{output});
    }
}