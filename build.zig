const std = @import("std");

/// Turned into interface tables by `wayland-scanner`. The requests are written
/// by hand in `src/desktop/wl.zig`.
const protocols = [_][]const u8{
    "input-method-unstable-v1",
    "input-method-unstable-v2",
    "virtual-keyboard-unstable-v1",
    // For the sign on the screen.
    "wlr-layer-shell-unstable-v1",
    "xdg-shell", // layer-shell names its popups
    "viewporter",
    "fractional-scale-v1",
};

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
    const desktop = b.createModule(.{
        .root_source_file = b.path("src/desktop/root.zig"),
        .target = target,
        .optimize = optimize,
        .link_libc = true,
        .imports = &.{.{ .name = "session", .module = session }},
    });
    // A test compares it with the layouts.
    desktop.addAnonymousImport("qelem.xml", .{ .root_source_file = b.path("packaging/qelem.xml") });
    for (protocols) |name| {
        const scan = b.addSystemCommand(&.{ "wayland-scanner", "private-code" });
        scan.addFileArg(b.path(b.fmt("protocols/{s}.xml", .{name})));
        desktop.addCSourceFile(.{ .file = scan.addOutputFileArg(b.fmt("{s}.c", .{name})), .flags = &.{} });
    }
    for ([_][]const u8{ "wayland-client", "xkbcommon" }) |lib| desktop.linkSystemLibrary(lib, .{});

    const main = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{
            .{ .name = "engine", .module = engine },
            .{ .name = "desktop", .module = desktop },
        },
    });

    const about = b.addOptions();
    about.addOption([]const u8, "version", @import("build.zig.zon").version);
    main.addOptions("about", about);

    const exe = b.addExecutable(.{ .name = "qelem", .root_module = main });
    // A release is built for an older glibc than the libraries here were. The
    // computer it runs on has its own.
    exe.linker_allow_shlib_undefined = true;
    b.installArtifact(exe);

    // How each desktop finds it. They expect the program in /usr/bin.
    b.installFile("packaging/qelem.xml", "share/ibus/component/qelem.xml");
    b.installFile("packaging/qelem.desktop", "share/applications/qelem.desktop");
    b.installFile("packaging/qelem.service", "lib/systemd/user/qelem.service");
    b.installFile("assets/qelem.svg", "share/icons/hicolor/scalable/apps/qelem.svg");
    for ([_][]const u8{ "qelem-amharic-symbolic.svg", "qelem-english-symbolic.svg" }) |name| {
        b.installFile(b.fmt("assets/{s}", .{name}), b.fmt("share/icons/hicolor/symbolic/apps/{s}", .{name}));
    }

    const test_step = b.step("test", "Run unit tests");
    for ([_]*std.Build.Module{ engine, session, desktop }) |layer| {
        const tests = b.addTest(.{ .root_module = layer });
        test_step.dependOn(&b.addRunArtifact(tests).step);
    }
}
