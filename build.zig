const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // Phantom is a build-time package dependency declared in build.zig.zon.
    // The framework modules are compiled into nebula; there is no Phantom
    // runtime, daemon, or installed filesystem tree.
    //
    // Phantom exposes three modules:
    //   phantom        core runtime, UI, widgets, GPU
    //   phantom-term   terminal server/PTY/VT/grid (re-exports the core)
    //   phantom-audio  audio output sink
    // Nebula is a terminal multiplexer, so it consumes phantom-term.
    const phantom_dep = b.dependency("phantom", .{ .target = target, .optimize = optimize });
    const term = phantom_dep.module("phantom-term");

    const mux = b.createModule(.{
        .root_source_file = b.path("src/mux/protocol.zig"),
        .target = target,
        .optimize = optimize,
    });
    mux.link_libc = true;
    mux.addImport("phantom-term", term);

    const socket_lifecycle = b.createModule(.{
        .root_source_file = b.path("src/lifecycle/socket.zig"),
        .target = target,
        .optimize = optimize,
    });
    socket_lifecycle.link_libc = true;

    const app = b.createModule(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });
    app.link_libc = true;
    app.addImport("phantom-term", term);
    app.addImport("mux", mux);
    app.addImport("socket_lifecycle", socket_lifecycle);
    const exe = b.addExecutable(.{ .name = "nebula", .root_module = app });
    b.installArtifact(exe);

    // The shipped binary must depend only on system libraries: Phantom is
    // compiled in, never linked at runtime.
    const standalone = b.addSystemCommand(&.{ "sh", "tools/check-standalone.sh" });
    standalone.addFileArg(exe.getEmittedBin());
    b.step("standalone", "Prove the built binary depends only on system libraries, not Phantom").dependOn(&standalone.step);

    const dist = b.step("dist", "Create the standalone release directory");
    const install_dist = b.addInstallBinFile(exe.getEmittedBin(), "nebula");
    dist.dependOn(&install_dist.step);

    const run = b.addRunArtifact(exe);
    run.step.dependOn(b.getInstallStep());
    b.step("run", "Run Nebula").dependOn(&run.step);

    const unit = b.addTest(.{
        .name = "nebula-protocol-tests",
        .root_module = mux,
    });
    const run_unit = b.addRunArtifact(unit);
    const lifecycle_unit = b.addTest(.{
        .name = "nebula-socket-lifecycle-tests",
        .root_module = socket_lifecycle,
    });
    const run_lifecycle_unit = b.addRunArtifact(lifecycle_unit);
    const test_step = b.step("test", "Run protocol, socket lifecycle and CLI tests");
    test_step.dependOn(&run_unit.step);
    test_step.dependOn(&run_lifecycle_unit.step);

    const cli_options = b.addOptions();
    cli_options.addOptionPath("nebula_exe", exe.getEmittedBin());
    const cli_mod = b.createModule(.{
        .root_source_file = b.path("tests/cli_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    cli_mod.link_libc = true;
    cli_mod.addImport("build_options", cli_options.createModule());
    const cli_tests = b.addTest(.{ .name = "nebula-cli-tests", .root_module = cli_mod });
    cli_tests.step.dependOn(&exe.step);
    const run_cli = b.addRunArtifact(cli_tests);
    test_step.dependOn(&run_cli.step);

    const e2e_options = b.addOptions();
    e2e_options.addOptionPath("rex_exe", exe.getEmittedBin());
    const e2e_mod = b.createModule(.{
        .root_source_file = b.path("tests/e2e_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    e2e_mod.link_libc = true;
    e2e_mod.addImport("phantom-term", term);
    e2e_mod.addImport("build_options", e2e_options.createModule());
    e2e_mod.addImport("protocol", b.createModule(.{
        .root_source_file = b.path("src/mux/protocol.zig"),
        .target = target,
        .optimize = optimize,
        .imports = &.{.{ .name = "phantom-term", .module = term }},
    }));
    const e2e = b.addTest(.{ .name = "nebula-e2e", .root_module = e2e_mod });
    e2e.step.dependOn(&exe.step);
    const run_e2e = b.addRunArtifact(e2e);
    b.step("test-e2e", "Run real multiplexer lifecycle tests").dependOn(&run_e2e.step);

    // Socket lifecycle: drives the real binary's start-up refusal, reclaim and
    // SIGTERM shutdown paths over real Unix sockets.
    const lifecycle_options = b.addOptions();
    lifecycle_options.addOptionPath("nebula_exe", exe.getEmittedBin());
    const lifecycle_mod = b.createModule(.{
        .root_source_file = b.path("tests/lifecycle_test.zig"),
        .target = target,
        .optimize = optimize,
    });
    lifecycle_mod.link_libc = true;
    lifecycle_mod.addImport("build_options", lifecycle_options.createModule());
    lifecycle_mod.addImport("socket_lifecycle", socket_lifecycle);
    const lifecycle_tests = b.addTest(.{
        .name = "nebula-socket-lifecycle-e2e",
        .root_module = lifecycle_mod,
    });
    lifecycle_tests.step.dependOn(&exe.step);
    const run_lifecycle_tests = b.addRunArtifact(lifecycle_tests);
    b.step(
        "test-lifecycle",
        "Run real socket lifecycle tests (refusal, reclaim, clean shutdown)",
    ).dependOn(&run_lifecycle_tests.step);
}
