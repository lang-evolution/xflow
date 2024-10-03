pub fn appendToArray(comptime T: type, arr1: []T, item: T) []T {
    const a: []const T = arr1;
    const b: []const T = &.{item};
    const c = a ++ b;
    return @constCast(c);
}

pub fn prettyPrintType(comptime T: type) []const u8 {
    var output: []const u8 = "";

    switch (@typeInfo(T)) {
        .Struct => |str| {
            inline for (str.fields) |field| {
                output = output ++ " " ++ field.name ++ ": (" ++ prettyPrintType(field.type) ++ ")";
            }
        },
        .Union => |uni| {
            inline for (uni.fields) |field| {
                output = output ++ " " ++ field.name ++ ": (" ++ prettyPrintType(field.type) ++ ")";
            }
        },
        .Pointer => |ptr| {
            _ = ptr;
            return "ptr";
        },
        else => {
            return @typeName(T);
        },
    }
 
    return output;
}
