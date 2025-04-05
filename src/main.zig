// nebula prototype entry point (the multiplexer).
const std = @import("std");
pub fn main() !void {
    var args = std.process.args();
    _ = args.skip();
    const out = std.io.getStdOut().writer();
    if (args.next()) |a| {