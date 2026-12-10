const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const exe = b.addExecutable(.{
        .name = "zpire-server",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/server_main.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    b.installArtifact(exe);

    const options = b.addOptions();
    options.addOptionPath("zpire_server", exe.getEmittedBin());

    const tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/server_main.zig"),
            .target = target,
            .optimize = optimize,
            .imports = &.{
                .{ .name = "build_options", .module = options.createModule() },
            },
        }),
    });
    const run_tests = b.addRunArtifact(tests);
    const test_step = b.step("test", "Run tests");
    test_step.dependOn(&run_tests.step);

    // Always release. A debug bench measures safety checks, not the certificate check.
    const bench_options = b.addOptions();
    bench_options.addOption([]const u8, "version", "0.0.0");
    const x509_mod = b.createModule(.{
        .root_source_file = b.path("src/x509.zig"),
        .target = target,
        .optimize = .ReleaseFast,
    });
    const bench_mod = b.createModule(.{
        .root_source_file = b.path("bench/check.zig"),
        .target = target,
        .optimize = .ReleaseFast,
        .imports = &.{
            .{ .name = "x509", .module = x509_mod },
            .{ .name = "build_options", .module = bench_options.createModule() },
        },
    });
    const bench_exe = b.addExecutable(.{ .name = "zpire-bench", .root_module = bench_mod });
    const run_bench = b.addRunArtifact(bench_exe);
    const bench_step = b.step("bench", "Time the authority check (ReleaseFast)");
    bench_step.dependOn(&run_bench.step);
}
