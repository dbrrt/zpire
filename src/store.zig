const std = @import("std");

const Allocator = std.mem.Allocator;

const state_name = "state.json";
const lock_name = "lock";
const x509_name = "x509.key";
const jwt_name = "jwt.key";

pub const Material = struct {
    trust_domain: []u8,
    sequence: u32,
    x509_seed: [32]u8,
    jwt_seed: [32]u8,
    certificate: []u8,
    not_before: i64,
    not_after: i64,
    ca_ttl: u64,
    default_x509_svid_ttl: u64,
    default_jwt_svid_ttl: u64,
};

pub const Store = struct {
    io: std.Io,
    gpa: Allocator,
    dir: std.Io.Dir,
    lock_file: std.Io.File,
    material: ?Material,
    fresh: bool,

    pub fn deinit(self: *Store) void {
        if (self.material) |*material| {
            self.gpa.free(material.trust_domain);
            self.gpa.free(material.certificate);
        }
        self.lock_file.unlock(self.io);
        self.lock_file.close(self.io);
        self.dir.close(self.io);
        self.* = undefined;
    }

    pub fn commit(self: *Store, input: Material) !void {
        if (!self.fresh) return error.AlreadyCreated;
        try writeKey(self, x509_name, &input.x509_seed);
        try writeKey(self, jwt_name, &input.jwt_seed);

        const cert_len = std.base64.standard.Encoder.calcSize(input.certificate.len);
        const cert_b64 = try self.gpa.alloc(u8, cert_len);
        defer self.gpa.free(cert_b64);
        _ = std.base64.standard.Encoder.encode(cert_b64, input.certificate);

        var body: std.Io.Writer.Allocating = .init(self.gpa);
        defer body.deinit();
        try std.json.Stringify.value(.{
            .trust_domain = input.trust_domain,
            .sequence = input.sequence,
            .x509_key = x509_name,
            .jwt_key = jwt_name,
            .certificate_der = cert_b64,
            .not_before = input.not_before,
            .not_after = input.not_after,
            .ca_ttl = input.ca_ttl,
            .default_x509_svid_ttl = input.default_x509_svid_ttl,
            .default_jwt_svid_ttl = input.default_jwt_svid_ttl,
        }, .{}, &body.writer);

        var atomic = try self.dir.createFileAtomic(self.io, state_name, .{
            .replace = true,
            .permissions = mode(0o600),
        });
        defer atomic.deinit(self.io);
        try atomic.file.writeStreamingAll(self.io, body.written());
        try atomic.file.sync(self.io);
        try atomic.replace(self.io);
        try self.dir.setFilePermissions(self.io, state_name, mode(0o600), .{});

        const trust_domain = try self.gpa.dupe(u8, input.trust_domain);
        errdefer self.gpa.free(trust_domain);
        const certificate = try self.gpa.dupe(u8, input.certificate);
        self.material = .{
            .trust_domain = trust_domain,
            .sequence = input.sequence,
            .x509_seed = input.x509_seed,
            .jwt_seed = input.jwt_seed,
            .certificate = certificate,
            .not_before = input.not_before,
            .not_after = input.not_after,
            .ca_ttl = input.ca_ttl,
            .default_x509_svid_ttl = input.default_x509_svid_ttl,
            .default_jwt_svid_ttl = input.default_jwt_svid_ttl,
        };
        self.fresh = false;
    }
};

pub fn open(gpa: Allocator, io: std.Io, data_dir: []const u8) !Store {
    try std.Io.Dir.cwd().createDirPath(io, data_dir);
    var dir = try std.Io.Dir.cwd().openDir(io, data_dir, .{ .iterate = true });
    errdefer dir.close(io);
    try dir.setPermissions(io, mode(0o700));

    const lock_file = try dir.createFile(io, lock_name, .{
        .truncate = false,
        .permissions = mode(0o600),
    });
    errdefer lock_file.close(io);
    if (!try lock_file.tryLock(io, .exclusive)) return error.Locked;

    const stat = dir.statFile(io, state_name, .{}) catch |err| switch (err) {
        error.FileNotFound => {
            return .{
                .io = io,
                .gpa = gpa,
                .dir = dir,
                .lock_file = lock_file,
                .material = null,
                .fresh = true,
            };
        },
        else => |e| return e,
    };
    _ = stat;

    const material = try loadMaterial(gpa, io, dir);
    return .{
        .io = io,
        .gpa = gpa,
        .dir = dir,
        .lock_file = lock_file,
        .material = material,
        .fresh = false,
    };
}

fn writeKey(self: *Store, name: []const u8, seed: *const [32]u8) !void {
    const file = try self.dir.createFile(self.io, name, .{
        .permissions = mode(0o600),
    });
    defer file.close(self.io);
    try file.writeStreamingAll(self.io, seed);
    try file.sync(self.io);
    try self.dir.setFilePermissions(self.io, name, mode(0o600), .{});
}

const StateFile = struct {
    trust_domain: []const u8,
    sequence: u32,
    x509_key: []const u8,
    jwt_key: []const u8,
    certificate_der: []const u8,
    not_before: i64,
    not_after: i64,
    ca_ttl: u64,
    default_x509_svid_ttl: u64,
    default_jwt_svid_ttl: u64,
};

fn loadMaterial(gpa: Allocator, io: std.Io, dir: std.Io.Dir) !Material {
    const text = try dir.readFileAlloc(io, state_name, gpa, .limited(1 << 20));
    defer gpa.free(text);
    var parsed = try std.json.parseFromSlice(StateFile, gpa, text, .{});
    defer parsed.deinit();
    const state = parsed.value;
    if (state.sequence == 0) return error.Corrupt;
    if (!std.mem.eql(u8, state.x509_key, x509_name) or !std.mem.eql(u8, state.jwt_key, jwt_name)) {
        return error.Corrupt;
    }

    const cert_len = try std.base64.standard.Decoder.calcSizeForSlice(state.certificate_der);
    const certificate = try gpa.alloc(u8, cert_len);
    errdefer gpa.free(certificate);
    try std.base64.standard.Decoder.decode(certificate, state.certificate_der);

    const trust_domain = try gpa.dupe(u8, state.trust_domain);
    errdefer gpa.free(trust_domain);

    return .{
        .trust_domain = trust_domain,
        .sequence = state.sequence,
        .x509_seed = try readKey(gpa, io, dir, x509_name),
        .jwt_seed = try readKey(gpa, io, dir, jwt_name),
        .certificate = certificate,
        .not_before = state.not_before,
        .not_after = state.not_after,
        .ca_ttl = state.ca_ttl,
        .default_x509_svid_ttl = state.default_x509_svid_ttl,
        .default_jwt_svid_ttl = state.default_jwt_svid_ttl,
    };
}

fn readKey(gpa: Allocator, io: std.Io, dir: std.Io.Dir, name: []const u8) ![32]u8 {
    // allocRemaining treats a read that fills the limit as StreamTooLong, so the
    // cap has to sit strictly above the 32-byte seed.
    const bytes = try dir.readFileAlloc(io, name, gpa, .limited(64));
    defer gpa.free(bytes);
    if (bytes.len != 32) return error.Corrupt;
    var seed: [32]u8 = undefined;
    @memcpy(&seed, bytes);
    return seed;
}

fn mode(bits: u16) std.Io.File.Permissions {
    return .fromMode(@intCast(bits));
}

fn sampleMaterial(gpa: Allocator) !Material {
    var x509_seed: [32]u8 = undefined;
    var jwt_seed: [32]u8 = undefined;
    @memset(&x509_seed, 0x11);
    @memset(&jwt_seed, 0x22);
    return .{
        .trust_domain = try gpa.dupe(u8, "example.org"),
        .sequence = 1,
        .x509_seed = x509_seed,
        .jwt_seed = jwt_seed,
        .certificate = try gpa.dupe(u8, &[_]u8{ 0x30, 0x03, 0x01, 0x01, 0xff }),
        .not_before = 1_700_000_000,
        .not_after = 1_700_086_400,
        .ca_ttl = 86400,
        .default_x509_svid_ttl = 3600,
        .default_jwt_svid_ttl = 300,
    };
}

test "first open commits and a second open fails while the lock is held" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    defer tmp.cleanup();
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const data_dir = path_buf[0..path_len];

    var first = try open(gpa, io, data_dir);
    defer first.deinit();
    try std.testing.expect(first.fresh);
    const dir_stat = try first.dir.stat(io);
    try std.testing.expectEqual(@as(u32, 0o700), @as(u32, @intCast(dir_stat.permissions.toMode() & 0o777)));

    var input = try sampleMaterial(gpa);
    defer gpa.free(input.trust_domain);
    defer gpa.free(input.certificate);
    try first.commit(input);
    try std.testing.expect(!first.fresh);
    try std.testing.expectEqualSlices(u8, &input.x509_seed, &first.material.?.x509_seed);
    try std.testing.expectEqualSlices(u8, input.certificate, first.material.?.certificate);

    const key_stat = try first.dir.statFile(io, "x509.key", .{});
    try std.testing.expectEqual(@as(u32, 0o600), @as(u32, @intCast(key_stat.permissions.toMode() & 0o777)));

    try std.testing.expectError(error.Locked, open(gpa, io, data_dir));
}

test "reload after the lock is released returns the same material" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const data_dir = path_buf[0..path_len];

    var input = try sampleMaterial(gpa);
    defer gpa.free(input.trust_domain);
    defer gpa.free(input.certificate);
    {
        var created = try open(gpa, io, data_dir);
        defer created.deinit();
        try created.commit(input);
    }

    var loaded = try open(gpa, io, data_dir);
    defer loaded.deinit();
    try std.testing.expect(!loaded.fresh);
    const material = loaded.material.?;
    try std.testing.expectEqualStrings("example.org", material.trust_domain);
    try std.testing.expectEqual(@as(u32, 1), material.sequence);
    try std.testing.expectEqualSlices(u8, &input.x509_seed, &material.x509_seed);
    try std.testing.expectEqualSlices(u8, &input.jwt_seed, &material.jwt_seed);
    try std.testing.expectEqualSlices(u8, input.certificate, material.certificate);
    try std.testing.expectEqual(input.not_before, material.not_before);
    try std.testing.expectEqual(input.not_after, material.not_after);
    try std.testing.expectEqual(input.ca_ttl, material.ca_ttl);
    try std.testing.expectEqual(input.default_x509_svid_ttl, material.default_x509_svid_ttl);
    try std.testing.expectEqual(input.default_jwt_svid_ttl, material.default_jwt_svid_ttl);
}
