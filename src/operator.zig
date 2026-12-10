const std = @import("std");
const builtin = @import("builtin");

pub const max_frame: usize = 1 << 20;

var stop_write: std.atomic.Value(i32) = .init(-1);

pub fn peerAllowed(peer_uid: u32, server_uid: u32) bool {
    return peer_uid == server_uid or peer_uid == 0;
}

pub fn writeFrame(writer: *std.Io.Writer, payload: []const u8) !void {
    if (payload.len > max_frame) return error.FrameTooLarge;
    try writer.writeInt(u32, @intCast(payload.len), .big);
    try writer.writeAll(payload);
}

pub fn readFrame(reader: *std.Io.Reader, buf: []u8) ![]u8 {
    const len = try reader.takeInt(u32, .big);
    if (len > max_frame or len > buf.len) return error.FrameTooLarge;
    const n: usize = @intCast(len);
    try reader.readSliceAll(buf[0..n]);
    return buf[0..n];
}

pub const Docs = struct {
    pem: []const u8,
    spiffe: []const u8,
};

pub fn responseFor(gpa: std.mem.Allocator, payload: []const u8, docs: Docs) ![]u8 {
    const Request = struct {
        cmd: []const u8,
        format: []const u8 = "",
    };
    var parsed = std.json.parseFromSlice(Request, gpa, payload, .{}) catch {
        return jsonMessage(gpa, false, "error", "invalid request");
    };
    defer parsed.deinit();
    if (std.mem.eql(u8, parsed.value.cmd, "healthcheck")) {
        if (parsed.value.format.len != 0) return jsonMessage(gpa, false, "error", "invalid request");
        return gpa.dupe(u8, "{\"ok\":true}");
    }
    if (std.mem.eql(u8, parsed.value.cmd, "bundle")) {
        if (std.mem.eql(u8, parsed.value.format, "pem")) return jsonMessage(gpa, true, "pem", docs.pem);
        if (std.mem.eql(u8, parsed.value.format, "spiffe")) return jsonMessage(gpa, true, "spiffe", docs.spiffe);
        return jsonMessage(gpa, false, "error", "invalid format");
    }
    return jsonMessage(gpa, false, "error", "unknown command");
}

fn jsonMessage(gpa: std.mem.Allocator, ok: bool, name: []const u8, value: []const u8) ![]u8 {
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(gpa);
    try list.appendSlice(gpa, if (ok) "{\"ok\":true,\"" else "{\"ok\":false,\"");
    try list.appendSlice(gpa, name);
    try list.appendSlice(gpa, "\":\"");
    try appendJsonString(gpa, &list, value);
    try list.appendSlice(gpa, "\"}");
    return list.toOwnedSlice(gpa);
}

fn appendJsonString(gpa: std.mem.Allocator, list: *std.ArrayList(u8), value: []const u8) !void {
    for (value) |c| {
        switch (c) {
            '"' => try list.appendSlice(gpa, "\\\""),
            '\\' => try list.appendSlice(gpa, "\\\\"),
            '\n' => try list.appendSlice(gpa, "\\n"),
            '\r' => try list.appendSlice(gpa, "\\r"),
            '\t' => try list.appendSlice(gpa, "\\t"),
            else => {
                if (c < 0x20) {
                    var hex: [6]u8 = undefined;
                    const text = std.fmt.bufPrint(&hex, "\\u{x:0>4}", .{c}) catch unreachable;
                    try list.appendSlice(gpa, text);
                } else {
                    try list.append(gpa, c);
                }
            },
        }
    }
}

pub fn peerUid(fd: std.posix.fd_t) !u32 {
    switch (builtin.os.tag) {
        .linux => {
            var cred = extern struct {
                pid: i32,
                uid: u32,
                gid: u32,
            }{ .pid = 0, .uid = 0, .gid = 0 };
            var len: std.c.socklen_t = @sizeOf(@TypeOf(cred));
            if (std.c.getsockopt(fd, std.os.linux.SOL.SOCKET, std.os.linux.SO.PEERCRED, &cred, &len) != 0) {
                return error.Peer;
            }
            return cred.uid;
        },
        .macos, .ios, .tvos, .watchos, .visionos, .driverkit, .maccatalyst => {
            var uid: std.c.uid_t = 0;
            var gid: std.c.gid_t = 0;
            const c = struct {
                extern "c" fn getpeereid(fd: c_int, uid: *std.c.uid_t, gid: *std.c.gid_t) c_int;
            };
            if (c.getpeereid(fd, &uid, &gid) != 0) return error.Peer;
            return uid;
        },
        else => return error.Peer,
    }
}

const Bound = struct {
    io: std.Io,
    server: std.Io.net.Server,
    path: []const u8,
};

pub fn bind(io: std.Io, path: []const u8) !Bound {
    if (std.fs.path.dirname(path)) |parent| {
        try std.Io.Dir.cwd().createDirPath(io, parent);
        var parent_dir = try std.Io.Dir.cwd().openDir(io, parent, .{ .iterate = true });
        defer parent_dir.close(io);
        try parent_dir.setPermissions(io, mode(0o700));
    }
    std.Io.Dir.cwd().deleteFile(io, path) catch |err| switch (err) {
        error.FileNotFound => {},
        else => |e| return e,
    };
    const address = try std.Io.net.UnixAddress.init(path);
    const server = try address.listen(io, .{});
    try std.Io.Dir.cwd().setFilePermissions(io, path, mode(0o600), .{});
    return .{ .io = io, .server = server, .path = path };
}

pub fn closeBound(bound: *Bound) void {
    bound.server.deinit(bound.io);
    std.Io.Dir.cwd().deleteFile(bound.io, bound.path) catch {};
}

pub fn handleOne(io: std.Io, gpa: std.mem.Allocator, stream: std.Io.net.Stream, docs: Docs) !void {
    defer stream.close(io);
    const uid = peerUid(stream.socket.handle) catch return;
    const server_uid: u32 = std.c.geteuid();
    if (!peerAllowed(uid, server_uid)) return;

    var read_buf: [256]u8 = undefined;
    var reader = stream.reader(io, &read_buf);
    var frame_buf: [4096]u8 = undefined;
    const payload = readFrame(&reader.interface, &frame_buf) catch return;
    const response = try responseFor(gpa, payload, docs);
    defer gpa.free(response);

    var write_buf: [8192]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    try writeFrame(&writer.interface, response);
    try writer.interface.flush();
}

fn onStop(sig: std.posix.SIG) callconv(.c) void {
    _ = sig;
    const fd = stop_write.load(.acquire);
    if (fd < 0) return;
    const byte = [_]u8{'x'};
    _ = std.c.write(fd, &byte, 1);
}

pub fn serve(io: std.Io, gpa: std.mem.Allocator, operator_path: []const u8, node_path: []const u8, docs: Docs) !void {
    var operator_bound = try bind(io, operator_path);
    defer closeBound(&operator_bound);
    var node_bound = try bind(io, node_path);
    defer closeBound(&node_bound);

    var pipes: [2]std.posix.fd_t = undefined;
    if (std.c.pipe(&pipes) != 0) return error.Pipe;
    defer {
        _ = std.posix.system.close(pipes[0]);
        _ = std.posix.system.close(pipes[1]);
    }
    stop_write.store(@intCast(pipes[1]), .release);
    defer stop_write.store(-1, .release);

    const act: std.posix.Sigaction = .{
        .handler = .{ .handler = &onStop },
        .mask = std.posix.sigemptyset(),
        .flags = 0,
    };
    var old_int: std.posix.Sigaction = undefined;
    var old_term: std.posix.Sigaction = undefined;
    std.posix.sigaction(.INT, &act, &old_int);
    std.posix.sigaction(.TERM, &act, &old_term);
    defer {
        std.posix.sigaction(.INT, &old_int, null);
        std.posix.sigaction(.TERM, &old_term, null);
    }

    var frame_scratch: [8192]u8 = undefined;
    while (true) {
        var poll_fds = [_]std.posix.pollfd{
            .{ .fd = operator_bound.server.socket.handle, .events = std.posix.POLL.IN, .revents = 0 },
            .{ .fd = node_bound.server.socket.handle, .events = std.posix.POLL.IN, .revents = 0 },
            .{ .fd = pipes[0], .events = std.posix.POLL.IN, .revents = 0 },
        };
        _ = try std.posix.poll(&poll_fds, -1);
        if (poll_fds[2].revents != 0) break;
        if (poll_fds[0].revents != 0) {
            if (operator_bound.server.accept(io)) |stream| {
                handleClient(io, gpa, stream, docs, &frame_scratch) catch {};
            } else |_| {}
        }
        if (poll_fds[1].revents != 0) {
            if (node_bound.server.accept(io)) |stream| {
                stream.close(io);
            } else |_| {}
        }
    }
}

fn handleClient(io: std.Io, gpa: std.mem.Allocator, stream: std.Io.net.Stream, docs: Docs, frame_buf: []u8) !void {
    defer stream.close(io);
    const uid = peerUid(stream.socket.handle) catch return;
    if (!peerAllowed(uid, std.c.geteuid())) return;

    var read_buf: [256]u8 = undefined;
    var reader = stream.reader(io, &read_buf);
    const payload = try readFrame(&reader.interface, frame_buf);
    const response = try responseFor(gpa, payload, docs);
    defer gpa.free(response);

    var write_buf: [8192]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    try writeFrame(&writer.interface, response);
    try writer.interface.flush();
}

fn mode(bits: u16) std.Io.File.Permissions {
    return .fromMode(@intCast(bits));
}

fn tempSocket(gpa: std.mem.Allocator, root: []const u8, name: []const u8) ![]u8 {
    return std.fmt.allocPrint(gpa, "{s}/{s}", .{ root, name });
}

test "peer check allows the server uid and root only" {
    try std.testing.expect(peerAllowed(1000, 1000));
    try std.testing.expect(peerAllowed(0, 1000));
    try std.testing.expect(!peerAllowed(1001, 1000));
    try std.testing.expect(peerAllowed(0, 0));
}

test "frame codec round trip and oversized length" {
    var buf: [64]u8 = undefined;
    var writer = std.Io.Writer.fixed(&buf);
    try writeFrame(&writer, "{\"cmd\":\"healthcheck\"}");
    var reader = std.Io.Reader.fixed(writer.buffered());
    var payload: [64]u8 = undefined;
    const got = try readFrame(&reader, &payload);
    try std.testing.expectEqualStrings("{\"cmd\":\"healthcheck\"}", got);

    var huge = [_]u8{ 0xff, 0xff, 0xff, 0xff };
    var huge_reader = std.Io.Reader.fixed(&huge);
    try std.testing.expectError(error.FrameTooLarge, readFrame(&huge_reader, &payload));
}

test "healthcheck request and bundle responses" {
    const gpa = std.testing.allocator;
    const docs = Docs{ .pem = "-----BEGIN CERTIFICATE-----\nMIIB\n-----END CERTIFICATE-----\n", .spiffe = "{\"spiffe_sequence\":1}" };
    const health = try responseFor(gpa, "{\"cmd\":\"healthcheck\"}", docs);
    defer gpa.free(health);
    try std.testing.expectEqualStrings("{\"ok\":true}", health);

    const pem_resp = try responseFor(gpa, "{\"cmd\":\"bundle\",\"format\":\"pem\"}", docs);
    defer gpa.free(pem_resp);
    try std.testing.expect(std.mem.indexOf(u8, pem_resp, "\\n") != null);

    const spiffe_resp = try responseFor(gpa, "{\"cmd\":\"bundle\",\"format\":\"spiffe\"}", docs);
    defer gpa.free(spiffe_resp);
    try std.testing.expect(std.mem.startsWith(u8, spiffe_resp, "{\"ok\":true,\"spiffe\":"));
}

test "socket directory and socket modes and a same-uid healthcheck" {
    const gpa = std.testing.allocator;
    const io = std.testing.io;
    var tmp = std.testing.tmpDir(.{});
    defer tmp.cleanup();
    var path_buf: [std.posix.PATH_MAX]u8 = undefined;
    const path_len = try tmp.dir.realPath(io, &path_buf);
    const root = path_buf[0..path_len];
    const sock = try tempSocket(gpa, root, "private/api.sock");
    defer gpa.free(sock);
    try std.testing.expect(sock.len < std.Io.net.UnixAddress.max_len);

    var bound = try bind(io, sock);
    defer closeBound(&bound);

    const parent = std.fs.path.dirname(sock).?;
    const parent_stat = try std.Io.Dir.cwd().statFile(io, parent, .{});
    try std.testing.expectEqual(@as(u32, 0o700), @as(u32, @intCast(parent_stat.permissions.toMode() & 0o777)));
    const sock_stat = try std.Io.Dir.cwd().statFile(io, sock, .{});
    try std.testing.expectEqual(@as(u32, 0o600), @as(u32, @intCast(sock_stat.permissions.toMode() & 0o777)));
    try std.testing.expectEqual(@as(u32, 0), @as(u32, @intCast(sock_stat.permissions.toMode() & 0o077)));

    const docs = Docs{ .pem = "pem", .spiffe = "{}" };
    const thread = try std.Thread.spawn(.{}, clientHealthcheck, .{ io, sock });
    const stream = try bound.server.accept(io);
    const uid = try peerUid(stream.socket.handle);
    try std.testing.expectEqual(@as(u32, std.c.geteuid()), uid);
    try std.testing.expect(peerAllowed(uid, std.c.geteuid()));
    try handleOne(io, gpa, stream, docs);
    thread.join();
}

fn clientHealthcheck(io: std.Io, path: []const u8) void {
    const address = std.Io.net.UnixAddress.init(path) catch return;
    const stream = address.connect(io) catch return;
    defer stream.close(io);
    var write_buf: [64]u8 = undefined;
    var writer = stream.writer(io, &write_buf);
    writeFrame(&writer.interface, "{\"cmd\":\"healthcheck\"}") catch return;
    writer.interface.flush() catch return;
    var read_buf: [64]u8 = undefined;
    var reader = stream.reader(io, &read_buf);
    var payload: [64]u8 = undefined;
    const got = readFrame(&reader.interface, &payload) catch {
        std.debug.panic("healthcheck client read failed", .{});
    };
    if (!std.mem.eql(u8, got, "{\"ok\":true}")) std.debug.panic("unexpected healthcheck response", .{});
}
