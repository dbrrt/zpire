const std = @import("std");
const x509 = @import("x509.zig");

const Allocator = std.mem.Allocator;

pub const Material = struct {
    certificate: []const u8,
    x509_seed: [32]u8,
    jwt_seed: [32]u8,
};

pub fn pem(gpa: Allocator, der: []const u8) ![]u8 {
    const encoded_len = std.base64.standard.Encoder.calcSize(der.len);
    const encoded = try gpa.alloc(u8, encoded_len);
    defer gpa.free(encoded);
    _ = std.base64.standard.Encoder.encode(encoded, der);

    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(gpa);
    try list.appendSlice(gpa, "-----BEGIN CERTIFICATE-----\n");
    var offset: usize = 0;
    while (offset < encoded.len) {
        const end = @min(offset + 64, encoded.len);
        try list.appendSlice(gpa, encoded[offset..end]);
        try list.append(gpa, '\n');
        offset = end;
    }
    try list.appendSlice(gpa, "-----END CERTIFICATE-----\n");
    return list.toOwnedSlice(gpa);
}

pub fn spiffe(gpa: Allocator, material: Material) ![]u8 {
    const x509_xy = try x509.coordinates(material.x509_seed);
    const jwt_xy = try x509.coordinates(material.jwt_seed);
    const x509_x = encodeCoord(&x509_xy[0]);
    const x509_y = encodeCoord(&x509_xy[1]);
    const jwt_x = encodeCoord(&jwt_xy[0]);
    const jwt_y = encodeCoord(&jwt_xy[1]);
    const x509_kid = thumbprint(&x509_x, &x509_y);
    const jwt_kid = thumbprint(&jwt_x, &jwt_y);

    const x5c_len = std.base64.standard.Encoder.calcSize(material.certificate.len);
    const x5c = try gpa.alloc(u8, x5c_len);
    defer gpa.free(x5c);
    _ = std.base64.standard.Encoder.encode(x5c, material.certificate);

    return std.fmt.allocPrint(gpa,
        \\{{"keys":[{{"kty":"EC","crv":"P-256","x":"{s}","y":"{s}","use":"x509-svid","x5c":["{s}"],"kid":"{s}"}},{{"kty":"EC","crv":"P-256","x":"{s}","y":"{s}","use":"jwt-svid","kid":"{s}"}}],"spiffe_sequence":1}}
    , .{
        &x509_x,
        &x509_y,
        x5c,
        &x509_kid,
        &jwt_x,
        &jwt_y,
        &jwt_kid,
    });
}

fn encodeCoord(coord: *const [32]u8) [43]u8 {
    var out: [43]u8 = undefined;
    const n = std.base64.url_safe_no_pad.Encoder.calcSize(coord.len);
    std.debug.assert(n == out.len);
    _ = std.base64.url_safe_no_pad.Encoder.encode(&out, coord);
    return out;
}

fn thumbprint(x: *const [43]u8, y: *const [43]u8) [43]u8 {
    var canonical: [128]u8 = undefined;
    const text = std.fmt.bufPrint(&canonical, "{{\"crv\":\"P-256\",\"kty\":\"EC\",\"x\":\"{s}\",\"y\":\"{s}\"}}", .{
        x, y,
    }) catch unreachable;
    var digest: [32]u8 = undefined;
    std.crypto.hash.sha2.Sha256.hash(text, &digest, .{});
    var out: [43]u8 = undefined;
    _ = std.base64.url_safe_no_pad.Encoder.encode(&out, &digest);
    return out;
}

pub fn decodePem(gpa: Allocator, text: []const u8) ![]u8 {
    const begin = "-----BEGIN CERTIFICATE-----\n";
    const end = "-----END CERTIFICATE-----\n";
    if (!std.mem.startsWith(u8, text, begin) or !std.mem.endsWith(u8, text, end)) return error.InvalidPem;
    const body = text[begin.len .. text.len - end.len];
    var encoded: std.ArrayList(u8) = .empty;
    defer encoded.deinit(gpa);
    for (body) |c| {
        if (c == '\n' or c == '\r') continue;
        try encoded.append(gpa, c);
    }
    const der_len = try std.base64.standard.Decoder.calcSizeForSlice(encoded.items);
    const der = try gpa.alloc(u8, der_len);
    errdefer gpa.free(der);
    try std.base64.standard.Decoder.decode(der, encoded.items);
    return der;
}

test "pem is one certificate" {
    const gpa = std.testing.allocator;
    const der = [_]u8{ 0x30, 0x03, 0x01, 0x01, 0xff };
    const text = try pem(gpa, &der);
    defer gpa.free(text);
    try std.testing.expect(std.mem.startsWith(u8, text, "-----BEGIN CERTIFICATE-----\n"));
    try std.testing.expect(std.mem.endsWith(u8, text, "-----END CERTIFICATE-----\n"));
    const decoded = try decodePem(gpa, text);
    defer gpa.free(decoded);
    try std.testing.expectEqualSlices(u8, &der, decoded);
}

test "spiffe bundle has sequence 1 and both keys" {
    const gpa = std.testing.allocator;
    var x509_seed: [32]u8 = undefined;
    var jwt_seed: [32]u8 = undefined;
    @memset(&x509_seed, 0x11);
    @memset(&jwt_seed, 0x22);
    const issued = try x509.issue(gpa, x509_seed, "example.org", 1_700_000_000, 3600);
    defer gpa.free(issued.der);
    const doc = try spiffe(gpa, .{
        .certificate = issued.der,
        .x509_seed = x509_seed,
        .jwt_seed = jwt_seed,
    });
    defer gpa.free(doc);

    const Parsed = struct {
        keys: []const Key,
        spiffe_sequence: u32,
        const Key = struct {
            kty: []const u8,
            crv: []const u8,
            x: []const u8,
            y: []const u8,
            use: []const u8,
            x5c: ?[]const []const u8 = null,
            kid: []const u8,
        };
    };
    var parsed = try std.json.parseFromSlice(Parsed, gpa, doc, .{});
    defer parsed.deinit();
    try std.testing.expectEqual(@as(u32, 1), parsed.value.spiffe_sequence);
    try std.testing.expectEqual(@as(usize, 2), parsed.value.keys.len);

    const x509_key = parsed.value.keys[0];
    const jwt_key = parsed.value.keys[1];
    try std.testing.expectEqualStrings("EC", x509_key.kty);
    try std.testing.expectEqualStrings("P-256", x509_key.crv);
    try std.testing.expectEqualStrings("x509-svid", x509_key.use);
    try std.testing.expectEqualStrings("jwt-svid", jwt_key.use);
    const x5c = x509_key.x5c orelse return error.TestUnexpectedResult;
    try std.testing.expectEqual(@as(usize, 1), x5c.len);
    try std.testing.expect(jwt_key.x5c == null);
    try std.testing.expect(std.mem.indexOfScalar(u8, doc, ' ') == null);

    const der_len = try std.base64.standard.Decoder.calcSizeForSlice(x5c[0]);
    const der = try gpa.alloc(u8, der_len);
    defer gpa.free(der);
    try std.base64.standard.Decoder.decode(der, x5c[0]);
    try std.testing.expectEqualSlices(u8, issued.der, der);

    const xy = try x509.coordinates(x509_seed);
    var expect_x: [43]u8 = undefined;
    _ = std.base64.url_safe_no_pad.Encoder.encode(&expect_x, &xy[0]);
    try std.testing.expectEqualStrings(&expect_x, x509_key.x);
    try std.testing.expectEqual(@as(usize, 43), x509_key.kid.len);
    try std.testing.expectEqual(@as(usize, 43), jwt_key.kid.len);
}
