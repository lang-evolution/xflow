const std = @import("std");

// Although this function looks imperative, note that its job is to
// declaratively construct a build graph that will be executed by an external
// runner.
pub fn build(b: *std.Build) void {
    // Standard target options allows the person running `zig build` to choose
    // what target to build for. Here we do not override the defaults, which
    // means any target is allowed, and the default is native. Other options
    // for restricting supported target set are available.
    const target = b.standardTargetOptions(.{});

    // Standard optimization options allow the person running `zig build` to select
    // between Debug, ReleaseSafe, ReleaseFast, and ReleaseSmall. Here we do not
    // set a preferred release mode, allowing the user to decide how to optimize.
    const optimize = b.standardOptimizeOption(.{});

    const opts = .{ .target = target, .optimize = optimize };

    const lib = b.addStaticLibrary(.{
        .name = "xflow",
        // In this case the main source file is merely a path, however, in more
        // complicated build scripts, this could be a generated file.
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    addDependencies(b, lib, opts);

    // This declares intent for the library to be installed into the standard
    // location when the user invokes the "install" step (the default step when
    // running `zig build`).
    b.installArtifact(lib);

    const exe = b.addExecutable(.{
        .name = "xflow",
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    addDependencies(b, exe, opts);

    // This declares intent for the executable to be installed into the
    // standard location when the user invokes the "install" step (the default
    // step when running `zig build`).
    b.installArtifact(exe);

    // This *creates* a Run step in the build graph, to be executed when another
    // step is evaluated that depends on it. The next line below will establish
    // such a dependency.
    const run_cmd = b.addRunArtifact(exe);

    // By making the run step depend on the install step, it will be run from the
    // installation directory rather than directly from within the cache directory.
    // This is not necessary, however, if the application depends on other installed
    // files, this ensures they will be present and in the expected location.
    run_cmd.step.dependOn(b.getInstallStep());

    // This allows the user to pass arguments to the application in the build
    // command itself, like this: `zig build run -- arg1 arg2 etc`
    if (b.args) |args| {
        run_cmd.addArgs(args);
    }

    // This creates a build step. It will be visible in the `zig build --help` menu,
    // and can be selected like this: `zig build run`
    // This will evaluate the `run` step rather than the default, which is "install".
    const run_step = b.step("run", "Run the app");
    run_step.dependOn(&run_cmd.step);

    // Creates a step for unit testing. This only builds the test executable
    // but does not run it.
    const lib_unit_tests = b.addTest(.{
        .root_source_file = b.path("src/root.zig"),
        .target = target,
        .optimize = optimize,
    });

    addDependencies(b, lib_unit_tests, opts);

    const run_lib_unit_tests = b.addRunArtifact(lib_unit_tests);

    const exe_unit_tests = b.addTest(.{
        .root_source_file = b.path("src/main.zig"),
        .target = target,
        .optimize = optimize,
    });

    addDependencies(b, exe_unit_tests, opts);

    const run_exe_unit_tests = b.addRunArtifact(exe_unit_tests);

    // Similar to creating the run step earlier, this exposes a `test` step to
    // the `zig build --help` menu, providing a way for the user to request
    // running the unit tests.
    const test_step = b.step("test", "Run unit tests");
    test_step.dependOn(&run_lib_unit_tests.step);
    test_step.dependOn(&run_exe_unit_tests.step);

    const wasm_number_of_pages = 2148;

    const wasm_target = b.resolveTargetQuery(.{
        .cpu_arch = .wasm32,
        .os_tag = .wasi,
    });

    const wasm_exe = b.addExecutable(.{
        .name = "xflow-front",
        .root_source_file = b.path("src/front.zig"),
        .target = wasm_target,
        .optimize = .ReleaseSmall,
    });

    // <https://github.com/ziglang/zig/issues/8633>
    // wasm_exe.global_base = 6560;
    // wasm_exe.entry = .disabled;
    wasm_exe.rdynamic = true;
    // wasm_exe.import_memory = true;
    // wasm_exe.stack_size = std.wasm.page_size;

    wasm_exe.initial_memory = std.wasm.page_size * wasm_number_of_pages;
    wasm_exe.max_memory = std.wasm.page_size * wasm_number_of_pages;

    b.installArtifact(wasm_exe);
}

fn addDependencies(b: *std.Build, step: *std.Build.Step.Compile, opts: anytype) void {
    const pretty = b.dependency("pretty", opts);
    step.root_module.addImport("pretty", pretty.module("pretty"));

    const chameleon = b.dependency("chameleon", .{});
    step.root_module.addImport("chameleon", chameleon.module("chameleon"));

    const zap = b.dependency("zap", opts);

    step.root_module.addImport("zap", zap.module("zap"));
    step.linkLibrary(zap.artifact("facil.io"));

    step.linkLibC();
    step.linkLibCpp();

    // Bliss

    step.addIncludePath(b.path("bliss-0.77/src"));
    step.addCSourceFiles(.{
        .root = b.path("bliss-0.77/src"),
        .files = &.{
            "abstractgraph.cc",
            "bliss_C.cc",
            "defs.cc",
            "digraph.cc",
            "graph.cc",
            "orbit.cc",
            "partition.cc",
            "uintseqhash.cc",
            "utils.cc",
        },
    });

    // Continous Subgraph Matching
    step.addIncludePath(b.path("src"));
    step.addIncludePath(b.path("./ContinuousSubgraphMatching/"));
    
    step.addCSourceFiles(.{
        .root = b.path("./src"),
        .files = &.{
            "ContinuousSubgraphMatching.cpp",
        },
    });
    step.addCSourceFiles(.{
        .root = b.path("./ContinuousSubgraphMatching/"),
        .files = &.{
            "graph/graph.cpp",
            "graph/induced_graph.cpp",
            "matching/graphflow.cpp",
            "matching/matching.cpp",
            "utils/globals.cpp",
        },
    });
}
