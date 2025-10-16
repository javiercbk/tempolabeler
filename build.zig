const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Create a shared library for spa_wrapper.c
    const lib = b.addSharedLibrary(.{
        .name = "spa_wrapper",
        .target = target,
        .optimize = optimize,
    });

    // Add include paths for PipeWire, SPA, and link C standard library
    lib.addIncludePath(.{ .cwd_relative = "/usr/include/spa-0.2" });
    lib.addIncludePath(.{ .cwd_relative = "/usr/include/pipewire-0.3" });
    lib.linkLibC();

    // Add the C source file
    lib.addCSourceFile(.{
        .file = b.path("audio/spa_wrapper.c"),
        .flags = &.{ "-Wall", "-Wextra" },
    });

    // Install the shared library to audio/libspa_wrapper.so
    b.getInstallStep().dependOn(
        &b.addInstallFile(
            lib.getEmittedBin(),
            "audio/libspa_wrapper.so",
        ).step,
    );
}
