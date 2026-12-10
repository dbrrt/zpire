const std = @import("std");
const id = @import("id.zig");

const Allocator = std.mem.Allocator;

pub const default_socket_path = "/tmp/spire-server/private/api.sock";
pub const default_node_socket_path = "/tmp/spire-server/private/node.sock";
pub const default_ca_ttl: u64 = 24 * 60 * 60;
pub const default_x509_svid_ttl: u64 = 60 * 60;
pub const default_jwt_svid_ttl: u64 = 5 * 60;

pub const Config = struct {
    data_dir: []u8,
    trust_domain: []u8,
    socket_path: []u8,
    node_socket_path: []u8,
    ca_ttl: u64,
    default_x509_svid_ttl: u64,
    default_jwt_svid_ttl: u64,
    gpa: Allocator,

    pub fn deinit(self: *Config) void {
        self.gpa.free(self.data_dir);
        self.gpa.free(self.trust_domain);
        self.gpa.free(self.socket_path);
        self.gpa.free(self.node_socket_path);
        self.* = undefined;
    }
};

pub fn load(gpa: Allocator, io: std.Io, path: []const u8) !Config {
    const text = std.Io.Dir.cwd().readFileAlloc(io, path, gpa, .limited(1 << 20)) catch
        return error.InvalidConfig;
    defer gpa.free(text);
    return loadText(gpa, text);
}

pub fn loadText(gpa: Allocator, text: []const u8) !Config {
    var parser = Parser{ .text = text };
    try parser.skip();
    if (!parser.eatIdent("server")) return error.InvalidConfig;
    try parser.skip();
    if (!parser.eat("{")) return error.InvalidConfig;

    var data_dir: ?[]const u8 = null;
    var trust_domain: ?[]const u8 = null;
    var socket_path: ?[]const u8 = null;
    var node_socket_path: ?[]const u8 = null;
    var ca_ttl: ?u64 = null;
    var x509_ttl: ?u64 = null;
    var jwt_ttl: ?u64 = null;

    while (true) {
        try parser.skip();
        if (parser.eat("}")) break;
        const key = parser.ident() orelse return error.InvalidConfig;
        try parser.skip();
        if (parser.peek() == '{') return error.InvalidConfig;
        if (!parser.eat("=")) return error.InvalidConfig;
        const value = try parser.string();

        if (std.mem.eql(u8, key, "data_dir")) {
            if (data_dir != null) return error.InvalidConfig;
            if (value.len == 0) return error.InvalidConfig;
            data_dir = value;
        } else if (std.mem.eql(u8, key, "trust_domain")) {
            if (trust_domain != null) return error.InvalidConfig;
            trust_domain = id.parseTrustDomain(value) catch return error.InvalidConfig;
        } else if (std.mem.eql(u8, key, "socket_path")) {
            if (socket_path != null) return error.InvalidConfig;
            if (value.len == 0) return error.InvalidConfig;
            socket_path = value;
        } else if (std.mem.eql(u8, key, "node_socket_path")) {
            if (node_socket_path != null) return error.InvalidConfig;
            if (value.len == 0) return error.InvalidConfig;
            node_socket_path = value;
        } else if (std.mem.eql(u8, key, "ca_ttl")) {
            if (ca_ttl != null) return error.InvalidConfig;
            ca_ttl = parseDuration(value) catch return error.InvalidConfig;
        } else if (std.mem.eql(u8, key, "ca_key_type")) {
            if (!std.mem.eql(u8, value, "ec-p256")) return error.InvalidConfig;
        } else if (std.mem.eql(u8, key, "default_x509_svid_ttl")) {
            if (x509_ttl != null) return error.InvalidConfig;
            x509_ttl = parseDuration(value) catch return error.InvalidConfig;
        } else if (std.mem.eql(u8, key, "default_jwt_svid_ttl")) {
            if (jwt_ttl != null) return error.InvalidConfig;
            jwt_ttl = parseDuration(value) catch return error.InvalidConfig;
        } else {
            return error.InvalidConfig;
        }
    }
    try parser.skip();
    if (parser.i != parser.text.len) return error.InvalidConfig;

    const data = data_dir orelse return error.InvalidConfig;
    const domain = trust_domain orelse return error.InvalidConfig;

    return .{
        .data_dir = try gpa.dupe(u8, data),
        .trust_domain = try gpa.dupe(u8, domain),
        .socket_path = try gpa.dupe(u8, socket_path orelse default_socket_path),
        .node_socket_path = try gpa.dupe(u8, node_socket_path orelse default_node_socket_path),
        .ca_ttl = ca_ttl orelse default_ca_ttl,
        .default_x509_svid_ttl = x509_ttl orelse default_x509_svid_ttl,
        .default_jwt_svid_ttl = jwt_ttl orelse default_jwt_svid_ttl,
        .gpa = gpa,
    };
}

pub fn parseDuration(text: []const u8) error{BadDuration}!u64 {
    if (text.len == 0 or !std.ascii.isDigit(text[0])) return error.BadDuration;
    var i: usize = 0;
    var n: u64 = 0;
    while (i < text.len and std.ascii.isDigit(text[i])) : (i += 1) {
        n = std.math.mul(u64, n, 10) catch return error.BadDuration;
        n = std.math.add(u64, n, text[i] - '0') catch return error.BadDuration;
    }
    if (n == 0) return error.BadDuration;
    const factor: u64 = if (i == text.len) 1 else if (i + 1 == text.len) switch (text[i]) {
        's' => 1,
        'm' => 60,
        'h' => 3600,
        else => return error.BadDuration,
    } else return error.BadDuration;
    return std.math.mul(u64, n, factor) catch error.BadDuration;
}

const Parser = struct {
    text: []const u8,
    i: usize = 0,

    fn skip(self: *Parser) !void {
        while (self.i < self.text.len) {
            const c = self.text[self.i];
            if (c == '#') {
                while (self.i < self.text.len and self.text[self.i] != '\n') self.i += 1;
                continue;
            }
            if (c == ' ' or c == '\t' or c == '\n' or c == '\r') {
                self.i += 1;
                continue;
            }
            break;
        }
    }

    fn peek(self: *Parser) ?u8 {
        if (self.i >= self.text.len) return null;
        return self.text[self.i];
    }

    fn eat(self: *Parser, literal: []const u8) bool {
        if (!std.mem.startsWith(u8, self.text[self.i..], literal)) return false;
        self.i += literal.len;
        return true;
    }

    fn eatIdent(self: *Parser, literal: []const u8) bool {
        if (!self.eat(literal)) return false;
        if (self.i < self.text.len and isIdent(self.text[self.i])) {
            self.i -= literal.len;
            return false;
        }
        return true;
    }

    fn ident(self: *Parser) ?[]const u8 {
        const start = self.i;
        if (start >= self.text.len or !isIdent(self.text[start])) return null;
        while (self.i < self.text.len and isIdent(self.text[self.i])) self.i += 1;
        return self.text[start..self.i];
    }

    fn string(self: *Parser) error{InvalidConfig}![]const u8 {
        self.skip() catch return error.InvalidConfig;
        if (self.peek() != '"') return error.InvalidConfig;
        self.i += 1;
        const start = self.i;
        while (self.i < self.text.len) {
            const c = self.text[self.i];
            if (c == '"') {
                const value = self.text[start..self.i];
                self.i += 1;
                return value;
            }
            if (c == '\n' or c == '\\') return error.InvalidConfig;
            self.i += 1;
        }
        return error.InvalidConfig;
    }
};

fn isIdent(c: u8) bool {
    return std.ascii.isAlphanumeric(c) or c == '_';
}

const sample =
    \\server {
    \\    data_dir = ".data/server"
    \\    trust_domain = "example.org"
    \\    socket_path = "/tmp/spire-server/private/api.sock"
    \\    node_socket_path = "/tmp/spire-server/private/node.sock"
    \\    ca_ttl = "24h"
    \\    ca_key_type = "ec-p256"
    \\    default_x509_svid_ttl = "1h"
    \\    default_jwt_svid_ttl = "5m"
    \\}
;

test "loadText sample block" {
    const gpa = std.testing.allocator;
    var cfg = try loadText(gpa, sample);
    defer cfg.deinit();
    try std.testing.expectEqualStrings(".data/server", cfg.data_dir);
    try std.testing.expectEqualStrings("example.org", cfg.trust_domain);
    try std.testing.expectEqualStrings(default_socket_path, cfg.socket_path);
    try std.testing.expectEqualStrings(default_node_socket_path, cfg.node_socket_path);
    try std.testing.expectEqual(default_ca_ttl, cfg.ca_ttl);
    try std.testing.expectEqual(default_x509_svid_ttl, cfg.default_x509_svid_ttl);
    try std.testing.expectEqual(default_jwt_svid_ttl, cfg.default_jwt_svid_ttl);
}

test "loadText defaults and comments" {
    const gpa = std.testing.allocator;
    const text =
        \\# a comment
        \\server {
        \\    data_dir = "/var/lib/zpire" # trailing
        \\    trust_domain = "example.org"
        \\}
    ;
    var cfg = try loadText(gpa, text);
    defer cfg.deinit();
    try std.testing.expectEqualStrings("/var/lib/zpire", cfg.data_dir);
    try std.testing.expectEqualStrings("example.org", cfg.trust_domain);
    try std.testing.expectEqualStrings(default_socket_path, cfg.socket_path);
    try std.testing.expectEqualStrings(default_node_socket_path, cfg.node_socket_path);
    try std.testing.expectEqual(default_ca_ttl, cfg.ca_ttl);
    try std.testing.expectEqual(default_x509_svid_ttl, cfg.default_x509_svid_ttl);
    try std.testing.expectEqual(default_jwt_svid_ttl, cfg.default_jwt_svid_ttl);
}

test "loadText durations" {
    const gpa = std.testing.allocator;
    const text =
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_ttl = "90"
        \\    default_x509_svid_ttl = "30s"
        \\    default_jwt_svid_ttl = "2m"
        \\}
    ;
    var cfg = try loadText(gpa, text);
    defer cfg.deinit();
    try std.testing.expectEqual(@as(u64, 90), cfg.ca_ttl);
    try std.testing.expectEqual(@as(u64, 30), cfg.default_x509_svid_ttl);
    try std.testing.expectEqual(@as(u64, 120), cfg.default_jwt_svid_ttl);
}

test "loadText rejects plugins bind keys unknown keys bad durations and bad domains" {
    const gpa = std.testing.allocator;
    const rejected = [_][]const u8{
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    plugins {
        \\        DataStore "sql" {}
        \\    }
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    bind_address = "127.0.0.1"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    bind_port = "8080"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    log_level = "DEBUG"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_ttl = "0"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_ttl = "-1"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_ttl = "1d"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_ttl = "1.5h"
        \\}
        ,
        \\server {
        \\    trust_domain = "example.org"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org"
        \\    ca_key_type = "rsa-2048"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "Example.org"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "example.org:443"
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = ""
        \\}
        ,
        \\server {
        \\    data_dir = "d"
        \\    trust_domain = "ex ample.org"
        \\}
        ,
    };
    for (rejected) |text| {
        try std.testing.expectError(error.InvalidConfig, loadText(gpa, text));
    }
}
