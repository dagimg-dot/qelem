const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The layers. Each is a module, so it can only use what is listed for it.
    const engine = b.createModule(.{
        .root_source_file = b.path("src/engine/root.zig"),
        .target = target,
        .optimize = optimize,
    });
    const session = b.createModule(.{
        .root_source_file = b.path("src/session/root.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "engine", .module = engine }},
    });
    const main = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "engine", .module = engine },
        },
    });

    const exe = b.addExecutable(.{ .name = "qelem", .root_module = main });
    b.installArtifact(exe);

    const test_step = b.step("test", "Run unit tests");
    for ([_]*std.Build.Module{ engine, session }) |layer| {
        const tests = b.addTest(.{ .root_module = layer });
        test_step.dependOn(&b.addRunArtifact(tests).step);
    }
}
