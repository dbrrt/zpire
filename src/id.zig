const std = @import("std");

pub const max_host_len = 255;

/// Accepts a trust-domain host. The returned slice is `host` itself.
/// Uppercase letters are rejected; this function does not lowercase them.
pub fn parseTrustDomain(host: []const u8) error{InvalidTrustDomain}![]const u8 {
    if (host.len == 0 or host.len > max_host_len) return error.InvalidTrustDomain;
    for (host) |c| {
        switch (c) {
            'a'...'z', '0'...'9', '.', '-', '_' => {},
            else => return error.InvalidTrustDomain,
        }
    }
    return host;
}

pub fn authoritySpiffeId(gpa: std.mem.Allocator, host: []const u8) error{OutOfMemory}![]u8 {
    return std.fmt.allocPrint(gpa, "spiffe://{s}", .{host});
}

test "trust domain host accepts example.org" {
    const host = try parseTrustDomain("example.org");
    try std.testing.expectEqualStrings("example.org", host);
}

test "trust domain host accepts letters digits dot dash underscore" {
    const host = try parseTrustDomain("a1-b_c.d");
    try std.testing.expectEqualStrings("a1-b_c.d", host);
}

test "trust domain host accepts 255 bytes" {
    const host = "a" ** 255;
    try std.testing.expectEqual(@as(usize, 255), (try parseTrustDomain(host)).len);
}

test "trust domain host rejects empty, port, userinfo, percent, uppercase, and overlong" {
    const rejected = [_][]const u8{
        "",
        "example.org:443",
        "user@example.org",
        "ex%61mple.org",
        "Example.org",
        "EXAMPLE",
        "example.org/path",
        "example.org?x",
        "example.org#frag",
        "example org",
        "spiffe://example.org",
        "a" ** 256,
    };
    for (rejected) |host| {
        try std.testing.expectError(error.InvalidTrustDomain, parseTrustDomain(host));
    }
}

test "authority spiffe id has no path" {
    const gpa = std.testing.allocator;
    const id = try authoritySpiffeId(gpa, "example.org");
    defer gpa.free(id);
    try std.testing.expectEqualStrings("spiffe://example.org", id);
}
