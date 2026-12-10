const std = @import("std");
const asn1 = @import("asn1.zig");
const id = @import("id.zig");

const Allocator = std.mem.Allocator;
const Ecdsa = std.crypto.sign.ecdsa.EcdsaP256Sha256;

pub const Authority = struct {
    der: []u8,
    not_before: i64,
    not_after: i64,
};

pub fn keyPair(seed: [32]u8) !Ecdsa.KeyPair {
    const secret = try Ecdsa.SecretKey.fromBytes(seed);
    return Ecdsa.KeyPair.fromSecretKey(secret);
}

pub fn coordinates(seed: [32]u8) ![2][32]u8 {
    const pair = try keyPair(seed);
    const point = pair.public_key.toUncompressedSec1();
    var out: [2][32]u8 = undefined;
    @memcpy(&out[0], point[1..33]);
    @memcpy(&out[1], point[33..65]);
    return out;
}

pub fn issue(
    gpa: Allocator,
    seed: [32]u8,
    trust_domain: []const u8,
    not_before: i64,
    ttl_seconds: u64,
) !Authority {
    _ = try id.parseTrustDomain(trust_domain);
    if (not_before < 0 or ttl_seconds == 0) return error.InvalidValidity;
    const not_after_u = std.math.add(u64, @intCast(not_before), ttl_seconds) catch return error.InvalidValidity;
    if (not_after_u > std.math.maxInt(i64)) return error.InvalidValidity;
    const not_after: i64 = @intCast(not_after_u);

    var arena_state = std.heap.ArenaAllocator.init(gpa);
    defer arena_state.deinit();
    const arena = arena_state.allocator();

    const pair = try keyPair(seed);
    const point = pair.public_key.toUncompressedSec1();

    var not_before_text: [15]u8 = undefined;
    var not_after_text: [15]u8 = undefined;
    try formatGeneralized(&not_before_text, not_before);
    try formatGeneralized(&not_after_text, not_after);

    const version_int = try asn1.integer(arena, &.{0x02});
    const version = try asn1.explicit(arena, 0, version_int);

    var serial_raw: [8]u8 = undefined;
    @memcpy(&serial_raw, seed[0..8]);
    serial_raw[0] &= 0x7f;
    if (std.mem.allEqual(u8, &serial_raw, 0)) serial_raw[7] = 1;
    const serial = try asn1.integer(arena, &serial_raw);

    const sig_oid = try asn1.oid(arena, &.{ 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x04, 0x03, 0x02 });
    const sig_alg = try asn1.sequence(arena, sig_oid);

    const name = try commonName(arena, trust_domain);
    const nb = try asn1.generalizedTime(arena, &not_before_text);
    const na = try asn1.generalizedTime(arena, &not_after_text);
    const validity = try asn1.sequence(arena, try asn1.concat(arena, &.{ nb, na }));

    const ec_oid = try asn1.oid(arena, &.{ 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01 });
    const curve_oid = try asn1.oid(arena, &.{ 0x2a, 0x86, 0x48, 0xce, 0x3d, 0x03, 0x01, 0x07 });
    const spki_alg = try asn1.sequence(arena, try asn1.concat(arena, &.{ ec_oid, curve_oid }));
    const spki_key = try asn1.bitString(arena, 0, &point);
    const spki = try asn1.sequence(arena, try asn1.concat(arena, &.{ spki_alg, spki_key }));

    const extensions = try authorityExtensions(arena, trust_domain, &point);
    const tbs_body = try asn1.concat(arena, &.{
        version, serial, sig_alg, name, validity, name, spki, extensions,
    });
    const tbs = try asn1.sequence(arena, tbs_body);

    const signature = try pair.sign(tbs, null);
    var sig_buf: [Ecdsa.Signature.der_encoded_length_max]u8 = undefined;
    const sig_der = signature.toDer(&sig_buf);
    const sig_bit = try asn1.bitString(arena, 0, sig_der);
    const cert_body = try asn1.concat(arena, &.{ tbs, sig_alg, sig_bit });
    const cert = try asn1.sequence(arena, cert_body);

    return .{
        .der = try gpa.dupe(u8, cert),
        .not_before = not_before,
        .not_after = not_after,
    };
}

fn commonName(arena: Allocator, trust_domain: []const u8) ![]u8 {
    const cn_oid = try asn1.oid(arena, &.{ 0x55, 0x04, 0x03 });
    const cn = try asn1.utf8String(arena, trust_domain);
    const atv = try asn1.sequence(arena, try asn1.concat(arena, &.{ cn_oid, cn }));
    const rdn = try asn1.set(arena, atv);
    return asn1.sequence(arena, rdn);
}

fn authorityExtensions(arena: Allocator, trust_domain: []const u8, point: *const [65]u8) ![]u8 {
    const ca_true = try asn1.boolean(arena, true);
    const basic = try extension(arena, &.{ 0x55, 0x1d, 0x13 }, true, try asn1.sequence(arena, ca_true));

    // keyCertSign is bit 5. Six named bits leave two unused bits in the octet.
    const usage = try extension(arena, &.{ 0x55, 0x1d, 0x0f }, true, try asn1.bitString(arena, 2, &.{0x04}));

    var ski_hash: [std.crypto.hash.Sha1.digest_length]u8 = undefined;
    std.crypto.hash.Sha1.hash(point, &ski_hash, .{});
    const ski = try extension(arena, &.{ 0x55, 0x1d, 0x0e }, false, try asn1.octetString(arena, &ski_hash));

    const spiffe = try id.authoritySpiffeId(arena, trust_domain);
    const uri = try asn1.contextPrimitive(arena, 6, spiffe);
    const san = try extension(arena, &.{ 0x55, 0x1d, 0x11 }, false, try asn1.sequence(arena, uri));

    const body = try asn1.concat(arena, &.{ basic, usage, ski, san });
    const seq = try asn1.sequence(arena, body);
    return asn1.explicit(arena, 3, seq);
}

fn extension(arena: Allocator, oid_bytes: []const u8, critical: bool, value: []const u8) ![]u8 {
    const id_der = try asn1.oid(arena, oid_bytes);
    const wrapped = try asn1.octetString(arena, value);
    const body = if (critical)
        try asn1.concat(arena, &.{ id_der, try asn1.boolean(arena, true), wrapped })
    else
        try asn1.concat(arena, &.{ id_der, wrapped });
    return asn1.sequence(arena, body);
}

fn formatGeneralized(buf: *[15]u8, unix_sec: i64) !void {
    if (unix_sec < 0) return error.InvalidValidity;
    const es = std.time.epoch.EpochSeconds{ .secs = @intCast(unix_sec) };
    const year_day = es.getEpochDay().calculateYearDay();
    const month_day = year_day.calculateMonthDay();
    const day_seconds = es.getDaySeconds();
    if (year_day.year > 9999) return error.InvalidValidity;
    _ = std.fmt.bufPrint(buf, "{d:0>4}{d:0>2}{d:0>2}{d:0>2}{d:0>2}{d:0>2}Z", .{
        year_day.year,
        month_day.month.numeric(),
        month_day.day_index + 1,
        day_seconds.getHoursIntoDay(),
        day_seconds.getMinutesIntoHour(),
        day_seconds.getSecondsIntoMinute(),
    }) catch return error.InvalidValidity;
}

test "authority certificate verifies as its own issuer" {
    const gpa = std.testing.allocator;
    var seed: [32]u8 = undefined;
    @memset(&seed, 0x11);
    const not_before: i64 = 1_700_000_000;
    const issued = try issue(gpa, seed, "example.org", not_before, 24 * 60 * 60);
    defer gpa.free(issued.der);

    const cert: std.crypto.Certificate = .{ .buffer = issued.der, .index = 0 };
    try std.crypto.Certificate.verify(cert, cert, not_before + 1);
    const parsed = try cert.parse();
    try std.testing.expectEqual(std.crypto.Certificate.Version.v3, parsed.version);
    try std.testing.expectEqual(std.crypto.Certificate.Algorithm.ecdsa_with_SHA256, parsed.signature_algorithm);
    try std.testing.expectEqualStrings("example.org", parsed.commonName());
    try std.testing.expect(std.mem.indexOf(u8, parsed.subjectAltName(), "spiffe://example.org") != null);
}
