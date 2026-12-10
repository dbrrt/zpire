const std = @import("std");
const asn1 = @import("asn1.zig");
const bundle = @import("bundle.zig");
const config = @import("config.zig");
const id = @import("id.zig");
const operator = @import("operator.zig");
const store = @import("store.zig");
const x509 = @import("x509.zig");

comptime {
    _ = asn1;
    _ = id;
}

test {
    _ = asn1;
    _ = bundle;
    _ = config;
    _ = id;
    _ = operator;
    _ = store;
    _ = x509;
}

const help_text =
    \\zpire-server --help
    \\zpire-server --version
    \\zpire-server run -config <file>
    \\zpire-server healthcheck [-socketPath <path>]
    \\zpire-server bundle show [-socketPath <path>] [-format pem|spiffe]
    \\
;

pub fn main(init: std.process.Init) void {
    command(init) catch |err| fail(init.io, describe(err));
}

fn fail(io: std.Io, message: []const u8) noreturn {
    var line_buf: [256]u8 = undefined;
    const line = std.fmt.bufPrint(&line_buf, "zpire-server: {s}\n", .{message}) catch "zpire-server: error\n";
    std.Io.File.stderr().writeStreamingAll(io, line) catch {};
    std.process.exit(1);
}

fn describe(err: anyerror) []const u8 {
    return switch (err) {
        error.MissingCommand => "missing command",
        error.UnknownCommand => "unknown command",
        error.UnknownFlag => "unknown flag",
        error.MissingFlagValue => "missing flag value",
        error.MissingConfig => "missing -config",
        error.BadFormat => "invalid format",
        error.InvalidConfig => "invalid config",
        error.Locked => "data directory is in use",
        error.Unhealthy => "server is not healthy",
        error.CannotConnect => "cannot connect",
        error.TrustDomainMismatch => "trust domain does not match the data directory",
        else => "error",
    };
}

fn command(init: std.process.Init) !void {
    var it = std.process.Args.Iterator.init(init.minimal.args);
    _ = it.next() orelse return error.MissingCommand;
    const first = it.next() orelse return error.MissingCommand;
    if (std.mem.eql(u8, first, "--help")) {
        if (it.next() != null) return error.UnknownFlag;
        try writeStdout(init.io, help_text);
        return;
    }
    if (std.mem.eql(u8, first, "--version")) {
        if (it.next() != null) return error.UnknownFlag;
        try writeStdout(init.io, "zpire-server 0.0.0\n");
        return;
    }
    if (std.mem.eql(u8, first, "run")) return cmdRun(init, &it);
    if (std.mem.eql(u8, first, "healthcheck")) return cmdHealth(init, &it);
    if (std.mem.eql(u8, first, "bundle")) return cmdBundle(init, &it);
    return error.UnknownCommand;
}

fn cmdRun(init: std.process.Init, it: *std.process.Args.Iterator) !void {
    var config_path: ?[]const u8 = null;
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "-config")) {
            if (config_path != null) return error.UnknownFlag;
            config_path = it.next() orelse return error.MissingFlagValue;
        } else return error.UnknownFlag;
    }
    const path = config_path orelse return error.MissingConfig;
    var cfg = try config.load(init.gpa, init.io, path);
    defer cfg.deinit();

    var opened = try store.open(init.gpa, init.io, cfg.data_dir);
    defer opened.deinit();
    if (opened.material) |material| {
        if (!std.mem.eql(u8, material.trust_domain, cfg.trust_domain)) return error.TrustDomainMismatch;
    } else {
        var x509_seed: [32]u8 = undefined;
        var jwt_seed: [32]u8 = undefined;
        try std.Io.randomSecure(init.io, &x509_seed);
        try std.Io.randomSecure(init.io, &jwt_seed);
        const now = std.Io.Timestamp.now(init.io, .real).toSeconds();
        const issued = try x509.issue(init.gpa, x509_seed, cfg.trust_domain, now, cfg.ca_ttl);
        defer init.gpa.free(issued.der);
        try opened.commit(.{
            .trust_domain = cfg.trust_domain,
            .sequence = 1,
            .x509_seed = x509_seed,
            .jwt_seed = jwt_seed,
            .certificate = issued.der,
            .not_before = issued.not_before,
            .not_after = issued.not_after,
            .ca_ttl = cfg.ca_ttl,
            .default_x509_svid_ttl = cfg.default_x509_svid_ttl,
            .default_jwt_svid_ttl = cfg.default_jwt_svid_ttl,
        });
    }

    const material = opened.material orelse return error.Corrupt;
    const pem_doc = try bundle.pem(init.gpa, material.certificate);
    defer init.gpa.free(pem_doc);
    const spiffe_doc = try bundle.spiffe(init.gpa, .{
        .certificate = material.certificate,
        .x509_seed = material.x509_seed,
        .jwt_seed = material.jwt_seed,
    });
    defer init.gpa.free(spiffe_doc);
    try operator.serve(init.io, init.gpa, cfg.socket_path, cfg.node_socket_path, .{
        .pem = pem_doc,
        .spiffe = spiffe_doc,
    });
}

fn cmdHealth(init: std.process.Init, it: *std.process.Args.Iterator) !void {
    const socket_path = try optionalSocket(it);
    const payload = exchange(init.io, init.gpa, socket_path orelse config.default_socket_path, "{\"cmd\":\"healthcheck\"}") catch
        return error.CannotConnect;
    defer init.gpa.free(payload);
    var parsed = try std.json.parseFromSlice(Reply, init.gpa, payload, .{});
    defer parsed.deinit();
    if (!parsed.value.ok) return error.Unhealthy;
    try writeStdout(init.io, "Server is healthy.\n");
}

fn cmdBundle(init: std.process.Init, it: *std.process.Args.Iterator) !void {
    const sub = it.next() orelse return error.UnknownCommand;
    if (!std.mem.eql(u8, sub, "show")) return error.UnknownCommand;
    var format_spiffe = false;
    var socket_path: ?[]const u8 = null;
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "-socketPath")) {
            if (socket_path != null) return error.UnknownFlag;
            socket_path = it.next() orelse return error.MissingFlagValue;
        } else if (std.mem.eql(u8, arg, "-format")) {
            const value = it.next() orelse return error.MissingFlagValue;
            if (std.mem.eql(u8, value, "pem")) format_spiffe = false else if (std.mem.eql(u8, value, "spiffe")) format_spiffe = true else return error.BadFormat;
        } else return error.UnknownFlag;
    }
    const request = if (format_spiffe)
        "{\"cmd\":\"bundle\",\"format\":\"spiffe\"}"
    else
        "{\"cmd\":\"bundle\",\"format\":\"pem\"}";
    const payload = exchange(init.io, init.gpa, socket_path orelse config.default_socket_path, request) catch
        return error.CannotConnect;
    defer init.gpa.free(payload);
    var parsed = try std.json.parseFromSlice(Reply, init.gpa, payload, .{});
    defer parsed.deinit();
    if (!parsed.value.ok) return error.CannotConnect;
    const document = if (format_spiffe) parsed.value.spiffe else parsed.value.pem;
    if (document.len == 0) return error.CannotConnect;
    try writeStdout(init.io, document);
    if (format_spiffe and !std.mem.endsWith(u8, document, "\n")) try writeStdout(init.io, "\n");
}

fn optionalSocket(it: *std.process.Args.Iterator) !?[]const u8 {
    var socket_path: ?[]const u8 = null;
    while (it.next()) |arg| {
        if (std.mem.eql(u8, arg, "-socketPath")) {
            if (socket_path != null) return error.UnknownFlag;
            socket_path = it.next() orelse return error.MissingFlagValue;
        } else return error.UnknownFlag;
    }
    return socket_path;
}

const Reply = struct {
    ok: bool,
    pem: []const u8 = "",
    spiffe: []const u8 = "",
    @"error": []const u8 = "",
};

fn exchange(io: std.Io, gpa: std.mem.Allocator, path: []const u8, request: []const u8) ![]u8 {
    const address = try std.Io.net.UnixAddress.init(path);
    const stream = try address.connect(io);
    defer stream.close(io);
    var write_buf: [256]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    try operator.writeFrame(&writer.interface, request);
    try writer.interface.flush();
    var read_buf: [8192]u8 = undefined;
    var reader = stream.reader(io, &read_buf);
    var frame: [65536]u8 = undefined;
    const payload = try operator.readFrame(&reader.interface, &frame);
    return gpa.dupe(u8, payload);
}

fn writeStdout(io: std.Io, bytes: []const u8) !void {
    try std.Io.File.stdout().writeStreamingAll(io, bytes);
}

// Process tests spawn zpire-server. The executable path is a build option.

fn serverExe() []const u8 {
    return @import("build_options").zpire_server;
}

const Fix = struct {
    gpa: std.mem.Allocator,
    io: std.Io,
    tmp: std.testing.TmpDir,
    root: []u8,
    data_dir: []u8,
    api: []u8,
    node: []u8,
    config_path: []u8,
    child: ?std.process.Child = null,

    fn deinit(self: *Fix) void {
        if (self.child) |*child| stopChild(self.io, child);
        self.gpa.free(self.root);
        self.gpa.free(self.data_dir);
        self.gpa.free(self.api);
        self.gpa.free(self.node);
        self.gpa.free(self.config_path);
        self.tmp.cleanup();
    }

    fn writeConfig(self: *Fix, trust_domain: []const u8, extra: []const u8) !void {
        const text = try std.fmt.allocPrint(self.gpa,
            \\server {{
            \\    data_dir = "{s}"
            \\    trust_domain = "{s}"
            \\    socket_path = "{s}"
            \\    node_socket_path = "{s}"
            \\    {s}
            \\}}
            \\
        , .{ self.data_dir, trust_domain, self.api, self.node, extra });
        defer self.gpa.free(text);
        try std.Io.Dir.cwd().writeFile(self.io, .{ .sub_path = self.config_path, .data = text });
    }

    fn start(self: *Fix) !void {
        self.child = try std.process.spawn(self.io, .{
            .argv = &.{ serverExe(), "run", "-config", self.config_path },
            .stdin = .ignore,
            .stdout = .inherit,
            .stderr = .inherit,
        });
    }

    fn waitHealthy(self: *Fix) !void {
        const started = std.Io.Timestamp.now(self.io, .real);
        while (true) {
            const result = try std.process.run(self.gpa, self.io, .{
                .argv = &.{ serverExe(), "healthcheck", "-socketPath", self.api },
            });
            defer self.gpa.free(result.stdout);
            defer self.gpa.free(result.stderr);
            if (result.term == .exited and result.term.exited == 0) {
                try std.testing.expectEqualStrings("Server is healthy.\n", result.stdout);
                try std.testing.expectEqualStrings("", result.stderr);
                return;
            }
            const now = std.Io.Timestamp.now(self.io, .real);
            if (now.nanoseconds - started.nanoseconds > 5 * std.time.ns_per_s) return error.Timeout;
            try std.Io.sleep(self.io, .{ .nanoseconds = 50 * std.time.ns_per_ms }, .real);
        }
    }

    fn show(self: *Fix, format: ?[]const u8) !std.process.RunResult {
        if (format) |value| {
            return std.process.run(self.gpa, self.io, .{
                .argv = &.{ serverExe(), "bundle", "show", "-socketPath", self.api, "-format", value },
            });
        }
        return std.process.run(self.gpa, self.io, .{
            .argv = &.{ serverExe(), "bundle", "show", "-socketPath", self.api },
        });
    }
};

fn openFix(gpa: std.mem.Allocator, io: std.Io) !Fix {
    var tmp = std.testing.tmpDir(.{ .iterate = true });
    errdefer tmp.cleanup();
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const root = try gpa.dupe(u8, path_buf[0..path_len]);
    errdefer gpa.free(root);
    const data_dir = try std.fmt.allocPrint(gpa, "{s}/data", .{root});
    errdefer gpa.free(data_dir);
    const api = try std.fmt.allocPrint(gpa, "{s}/private/api.sock", .{root});
    errdefer gpa.free(api);
    const node = try std.fmt.allocPrint(gpa, "{s}/private/node.sock", .{root});
    errdefer gpa.free(node);
    const config_path = try std.fmt.allocPrint(gpa, "{s}/server.conf", .{root});
    try std.testing.expect(api.len < std.Io.net.UnixAddress.max_len);
    return .{
        .gpa = gpa,
        .io = io,
        .tmp = tmp,
        .root = root,
        .data_dir = data_dir,
        .api = api,
        .node = node,
        .config_path = config_path,
    };
}

fn stopChild(io: std.Io, child: *std.process.Child) void {
    if (child.id) |pid| {
        std.posix.kill(pid, .TERM) catch {};
        _ = child.wait(io) catch {};
    }
}

fn expectExit1(result: std.process.RunResult) !void {
    switch (result.term) {
        .exited => |code| try std.testing.expectEqual(@as(u8, 1), code),
        else => return error.TestUnexpectedResult,
    }
    try std.testing.expect(std.mem.startsWith(u8, result.stderr, "zpire-server:"));
    try std.testing.expectEqual(@as(usize, 1), std.mem.count(u8, result.stderr, "\n"));
    try std.testing.expect(std.mem.indexOf(u8, result.stdout, "Server is healthy.") == null);
}

fn expectAbsent(io: std.Io, path: []const u8) !void {
    try std.testing.expectError(error.FileNotFound, std.Io.Dir.cwd().access(io, path, .{}));
}

test "run healthcheck creates a private data directory and a second run fails" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var fix = try openFix(gpa, io);
    defer fix.deinit();
    try fix.writeConfig("example.org", "");
    try expectAbsent(io, fix.data_dir);
    try fix.start();
    try fix.waitHealthy();

    const dir_stat = try std.Io.Dir.cwd().statFile(io, fix.data_dir, .{});
    try std.testing.expectEqual(@as(u32, 0o700), @as(u32, @intCast(dir_stat.permissions.toMode() & 0o777)));

    const second = try std.process.run(gpa, io, .{
        .argv = &.{ serverExe(), "run", "-config", fix.config_path },
    });
    defer gpa.free(second.stdout);
    defer gpa.free(second.stderr);
    try expectExit1(second);

    const again = try std.process.run(gpa, io, .{
        .argv = &.{ serverExe(), "healthcheck", "-socketPath", fix.api },
    });
    defer gpa.free(again.stdout);
    defer gpa.free(again.stderr);
    try std.testing.expectEqualStrings("Server is healthy.\n", again.stdout);
    try std.testing.expectEqual(@as(u8, 0), again.term.exited);
}

test "healthcheck with no server exits 1" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var fix = try openFix(gpa, io);
    defer fix.deinit();
    const result = try std.process.run(gpa, io, .{
        .argv = &.{ serverExe(), "healthcheck", "-socketPath", fix.api },
    });
    defer gpa.free(result.stdout);
    defer gpa.free(result.stderr);
    try expectExit1(result);
}

test "bundle show pem and spiffe stay the same across a restart" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var fix = try openFix(gpa, io);
    defer fix.deinit();
    try fix.writeConfig("example.org", "");
    try fix.start();
    try fix.waitHealthy();

    const pem1 = try fix.show(null);
    defer gpa.free(pem1.stdout);
    defer gpa.free(pem1.stderr);
    try std.testing.expectEqual(@as(u8, 0), pem1.term.exited);
    try std.testing.expectEqualStrings("", pem1.stderr);
    try std.testing.expect(std.mem.startsWith(u8, pem1.stdout, "-----BEGIN CERTIFICATE-----\n"));
    try std.testing.expect(std.mem.endsWith(u8, pem1.stdout, "-----END CERTIFICATE-----\n"));
    const der = try bundle.decodePem(gpa, pem1.stdout);
    defer gpa.free(der);
    const cert: std.crypto.Certificate = .{ .buffer = der, .index = 0 };
    const parsed = try cert.parse();
    try std.testing.expectEqualStrings("example.org", parsed.commonName());
    try std.testing.expect(std.mem.indexOf(u8, parsed.subjectAltName(), "spiffe://example.org") != null);

    const spiffe1 = try fix.show("spiffe");
    defer gpa.free(spiffe1.stdout);
    defer gpa.free(spiffe1.stderr);
    try std.testing.expectEqual(@as(u8, 0), spiffe1.term.exited);
    try expectSpiffeBundle(gpa, spiffe1.stdout);

    if (fix.child) |*child| {
        stopChild(io, child);
        fix.child = null;
    }
    try fix.start();
    try fix.waitHealthy();

    const pem2 = try fix.show(null);
    defer gpa.free(pem2.stdout);
    defer gpa.free(pem2.stderr);
    const spiffe2 = try fix.show("spiffe");
    defer gpa.free(spiffe2.stdout);
    defer gpa.free(spiffe2.stderr);
    try std.testing.expectEqualStrings(pem1.stdout, pem2.stdout);
    try std.testing.expectEqualStrings(spiffe1.stdout, spiffe2.stdout);

    const other = try fix.show("jwt");
    defer gpa.free(other.stdout);
    defer gpa.free(other.stderr);
    try expectExit1(other);
    try std.testing.expectEqualStrings("", other.stdout);
}

fn expectSpiffeBundle(gpa: std.mem.Allocator, text: []const u8) !void {
    const body = std.mem.trimEnd(u8, text, "\n");
    const Parsed = struct {
        keys: []const Key,
        spiffe_sequence: u32,
        const Key = struct {
            use: []const u8,
            x5c: ?[]const []const u8 = null,
        };
    };
    var parsed = try std.json.parseFromSlice(Parsed, gpa, body, .{
        .ignore_unknown_fields = true,
    });
    defer parsed.deinit();
    try std.testing.expectEqual(@as(u32, 1), parsed.value.spiffe_sequence);
    try std.testing.expectEqual(@as(usize, 2), parsed.value.keys.len);
    var saw_x509 = false;
    var saw_jwt = false;
    for (parsed.value.keys) |key| {
        if (std.mem.eql(u8, key.use, "x509-svid")) {
            saw_x509 = true;
            try std.testing.expectEqual(@as(usize, 1), (key.x5c orelse return error.TestUnexpectedResult).len);
        } else if (std.mem.eql(u8, key.use, "jwt-svid")) {
            saw_jwt = true;
            try std.testing.expect(key.x5c == null);
        }
    }
    try std.testing.expect(saw_x509);
    try std.testing.expect(saw_jwt);
}

fn rejectedConfig(gpa: std.mem.Allocator, name: []const u8, data_dir: []const u8) ![]u8 {
    if (std.mem.eql(u8, name, "domain-port")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org:443"
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "domain-empty")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = ""
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "domain-upper")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "Example.Org"
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "domain-space")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "ex ample.org"
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "bind-address")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org"
        \\    bind_address = "127.0.0.1"
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "bind-port")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org"
        \\    bind_port = "8081"
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "plugins")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org"
        \\    plugins {{
        \\        DataStore "sql" {{}}
        \\    }}
        \\}}
    , .{data_dir});
    if (std.mem.eql(u8, name, "unknown-key")) return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org"
        \\    log_level = "DEBUG"
        \\}}
    , .{data_dir});
    return std.fmt.allocPrint(gpa,
        \\server {{
        \\    data_dir = "{s}"
        \\    trust_domain = "example.org"
        \\    ca_key_type = "rsa-2048"
        \\}}
    , .{data_dir});
}

test "rejected configs exit 1 and leave no data directory" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    const cases = [_][]const u8{
        "run",
        "domain-port",
        "domain-empty",
        "domain-upper",
        "domain-space",
        "bind-address",
        "bind-port",
        "plugins",
        "unknown-key",
        "rsa",
    };
    for (cases) |name| {
        var fix = try openFix(gpa, io);
        defer fix.deinit();
        const argv: []const []const u8 = if (std.mem.eql(u8, name, "run"))
            &.{ serverExe(), "run" }
        else blk: {
            const text = try rejectedConfig(gpa, name, fix.data_dir);
            defer gpa.free(text);
            try std.Io.Dir.cwd().writeFile(io, .{ .sub_path = fix.config_path, .data = text });
            break :blk &.{ serverExe(), "run", "-config", fix.config_path };
        };
        const result = try std.process.run(gpa, io, .{ .argv = argv });
        defer gpa.free(result.stdout);
        defer gpa.free(result.stderr);
        try expectExit1(result);
        try expectAbsent(io, fix.data_dir);
    }
}

test "help and version exit 0 and unknown commands exit 1" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var fix = try openFix(gpa, io);
    defer fix.deinit();
    var exe_buf: [std.posix.PATH_MAX]u8 = undefined;
    const exe_len = try std.Io.Dir.cwd().realPathFile(io, serverExe(), &exe_buf);
    const exe = exe_buf[0..exe_len];

    const help = try std.process.run(gpa, io, .{
        .argv = &.{ exe, "--help" },
        .cwd = .{ .path = fix.root },
    });
    defer gpa.free(help.stdout);
    defer gpa.free(help.stderr);
    try std.testing.expectEqual(@as(u8, 0), help.term.exited);
    try std.testing.expectEqualStrings("", help.stderr);
    try std.testing.expect(std.mem.indexOf(u8, help.stdout, "zpire-server") != null);
    try std.testing.expect(std.mem.indexOf(u8, help.stdout, "run -config") != null);
    try std.testing.expect(std.mem.indexOf(u8, help.stdout, "healthcheck") != null);
    try std.testing.expect(std.mem.indexOf(u8, help.stdout, "bundle show") != null);

    const version = try std.process.run(gpa, io, .{
        .argv = &.{ exe, "--version" },
        .cwd = .{ .path = fix.root },
    });
    defer gpa.free(version.stdout);
    defer gpa.free(version.stderr);
    try std.testing.expectEqual(@as(u8, 0), version.term.exited);
    try std.testing.expectEqualStrings("zpire-server 0.0.0\n", version.stdout);
    try std.testing.expectEqualStrings("", version.stderr);

    const rejected = [_][]const []const u8{
        &.{ exe, "token", "generate" },
        &.{ exe, "entry" },
        &.{ exe, "agent" },
        &.{ exe, "federation" },
        &.{ exe, "nope" },
        &.{ exe, "--bogus" },
    };
    for (rejected) |argv| {
        const result = try std.process.run(gpa, io, .{
            .argv = argv,
            .cwd = .{ .path = fix.root },
        });
        defer gpa.free(result.stdout);
        defer gpa.free(result.stderr);
        try expectExit1(result);
    }

    var iter = fix.tmp.dir.iterate();
    const entry = try iter.next(io);
    try std.testing.expect(entry == null);
}
