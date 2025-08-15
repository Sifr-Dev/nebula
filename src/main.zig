// nebula prototype entry point (the multiplexer).
// prototype entry point for nebula
const std = @import("std");
pub fn main() !void { try std.io.getStdOut().writer().print("nebula: prototype ready\n", .{}); }
