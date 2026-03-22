const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const root_module = b.createModule(.{
        .root_source_file = b.path("src/mouse_listener.zig"),
        .target = target,
        .optimize = optimize,
    });

    const lib = b.addLibrary(.{
        .linkage = .dynamic,
        .name = "mouse_listener",
        .root_module = root_module,
    });

    const win32_dep = b.dependency("zigwin32", .{});
    root_module.addImport("win32", win32_dep.module("win32"));
    lib.linkLibC();

    b.installArtifact(lib);
}
