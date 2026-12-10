const std = @import("std");

const Allocator = std.mem.Allocator;

fn tagged(gpa: Allocator, tag_byte: u8, content: []const u8) error{ OutOfMemory, DerTooLong }![]u8 {
    if (content.len > 0xffff) return error.DerTooLong;
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(gpa);
    try list.append(gpa, tag_byte);
    if (content.len < 128) {
        try list.append(gpa, @intCast(content.len));
    } else if (content.len <= 0xff) {
        try list.append(gpa, 0x81);
        try list.append(gpa, @intCast(content.len));
    } else {
        try list.append(gpa, 0x82);
        try list.append(gpa, @intCast(content.len >> 8));
        try list.append(gpa, @intCast(content.len & 0xff));
    }
    try list.appendSlice(gpa, content);
    return list.toOwnedSlice(gpa);
}

pub fn concat(gpa: Allocator, parts: []const []const u8) error{OutOfMemory}![]u8 {
    var list: std.ArrayList(u8) = .empty;
    errdefer list.deinit(gpa);
    for (parts) |part| try list.appendSlice(gpa, part);
    return list.toOwnedSlice(gpa);
}

pub fn sequence(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x30, content);
}

pub fn set(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x31, content);
}

pub fn oid(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x06, content);
}

pub fn octetString(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x04, content);
}

pub fn utf8String(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x0c, content);
}

pub fn generalizedTime(gpa: Allocator, content: []const u8) ![]u8 {
    return tagged(gpa, 0x18, content);
}

pub fn boolean(gpa: Allocator, value: bool) ![]u8 {
    const body = [_]u8{if (value) 0xff else 0x00};
    return tagged(gpa, 0x01, &body);
}

/// Positive big-endian magnitude. A leading 0x00 is added when the high bit is set.
pub fn integer(gpa: Allocator, magnitude: []const u8) ![]u8 {
    var start: usize = 0;
    while (start + 1 < magnitude.len and magnitude[start] == 0) start += 1;
    const body = magnitude[start..];
    if (body.len == 0) return tagged(gpa, 0x02, &.{0});
    if (body[0] & 0x80 != 0) {
        const padded = try gpa.alloc(u8, body.len + 1);
        defer gpa.free(padded);
        padded[0] = 0;
        @memcpy(padded[1..], body);
        return tagged(gpa, 0x02, padded);
    }
    return tagged(gpa, 0x02, body);
}

pub fn bitString(gpa: Allocator, unused_bits: u8, payload: []const u8) ![]u8 {
    const body = try gpa.alloc(u8, payload.len + 1);
    defer gpa.free(body);
    body[0] = unused_bits;
    @memcpy(body[1..], payload);
    return tagged(gpa, 0x03, body);
}

/// Constructed context-specific EXPLICIT tag.
pub fn explicit(gpa: Allocator, number: u8, content: []const u8) ![]u8 {
    return tagged(gpa, 0xa0 | number, content);
}

/// Primitive context-specific tag. Used for a URI GeneralName.
pub fn contextPrimitive(gpa: Allocator, number: u8, content: []const u8) ![]u8 {
    return tagged(gpa, 0x80 | number, content);
}
