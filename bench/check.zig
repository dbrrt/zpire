//! Authority check. ReleaseFast.
//!
//! Issues one self-signed authority, writes bench/authority.der, then times
//! std.crypto.Certificate.verify of that certificate as its own issuer.
//! The reported figure is the median of five samples.

const std = @import("std");
const x509 = @import("x509");
const build_options = @import("build_options");

const iters: usize = 5000;
const warmup: usize = 1000;
const samples: usize = 5;
const not_before: i64 = 1_700_000_000;
const now: i64 = not_before + 1;

fn authority(gpa: std.mem.Allocator) ![]u8 {
    var seed: [32]u8 = undefined;
    @memset(&seed, 0x11);
    const issued = try x509.issue(gpa, seed, "example.org", not_before, 24 * 60 * 60);
    return issued.der;
}

fn check(der: []const u8) u8 {
    const cert: std.crypto.Certificate = .{ .buffer = der, .index = 0 };
    std.crypto.Certificate.verify(cert, cert, now) catch unreachable;
    return der[der.len - 1];
}

fn median(samples_ns: []i64) i64 {
    std.mem.sort(i64, samples_ns, {}, std.sort.asc(i64));
    return samples_ns[samples_ns.len / 2];
}

pub fn main(init: std.process.Init) !void {
    const der = try authority(init.gpa);
    defer init.gpa.free(der);

    const cert: std.crypto.Certificate = .{ .buffer = der, .index = 0 };
    try std.crypto.Certificate.verify(cert, cert, now);
    const parsed = try cert.parse();
    if (!std.mem.eql(u8, parsed.commonName(), "example.org")) return error.WrongCertificate;

    try std.Io.Dir.cwd().writeFile(init.io, .{ .sub_path = "bench/authority.der", .data = der });

    var i: usize = 0;
    while (i < warmup) : (i += 1) std.mem.doNotOptimizeAway(check(der));

    var timings: [samples]i64 = undefined;
    for (&timings) |*sample| {
        const start = std.Io.Clock.awake.now(init.io).nanoseconds;
        var sink: u8 = 0;
        var n: usize = 0;
        while (n < iters) : (n += 1) sink +%= check(der);
        const elapsed: i64 = @intCast(std.Io.Clock.awake.now(init.io).nanoseconds - start);
        std.mem.doNotOptimizeAway(sink);
        sample.* = @divTrunc(elapsed, iters);
    }

    var buf: [64]u8 = undefined;
    const line = try std.fmt.bufPrint(&buf, "zpire,{s},{d}\n", .{ build_options.version, median(&timings) });
    try std.Io.File.stdout().writeStreamingAll(init.io, line);
}
