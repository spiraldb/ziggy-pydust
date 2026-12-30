// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//         http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

const builtin = @import("builtin");
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const python_exe = b.option([]const u8, "python-exe", "Python executable to use") orelse "python";

    const pythonInc = getPythonIncludePath(b, python_exe) catch @panic("Missing python");
    const pythonLib = getPythonLibraryPath(b, python_exe) catch @panic("Missing python");
    const pythonVer = getPythonLDVersion(b, python_exe) catch @panic("Missing python");
    const pythonLibName = std.fmt.allocPrint(b.allocator, "python{s}", .{pythonVer}) catch @panic("Missing python");

    const test_step = b.step("test", "Run library tests");
    const docs_step = b.step("docs", "Generate docs");

    // We never build this lib, but we use it to generate docs.
    const pydust_lib = b.addLibrary(.{
        .linkage = .dynamic,
        .name = "pydust",
        .root_module = b.createModule(.{
            .root_source_file = b.path("pydust/src/pydust.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    pydust_lib.root_module.addImport("ffi", addFfi(b, target, optimize, pythonInc));
    const pydust_lib_mod = b.createModule(.{ .root_source_file = b.path("./pyconf.dummy.zig") });
    pydust_lib.root_module.addImport("pyconf", pydust_lib_mod);

    const pydust_docs = b.addInstallDirectory(.{
        .source_dir = pydust_lib.getEmittedDocs(),
        // Emit the Zig docs into zig-out/../docs/zig
        .install_dir = .{ .custom = "../docs" },
        .install_subdir = "zig",
    });
    docs_step.dependOn(&pydust_docs.step);

    const main_tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("pydust/src/pydust.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    main_tests.root_module.link_libc = true;
    main_tests.root_module.addLibraryPath(.{ .cwd_relative = pythonLib });
    main_tests.root_module.linkSystemLibrary(pythonLibName, .{});
    main_tests.root_module.addRPath(.{ .cwd_relative = pythonLib });
    main_tests.root_module.addImport("ffi", addFfi(b, target, optimize, pythonInc));
    const main_tests_mod = b.createModule(.{ .root_source_file = b.path("./pyconf.dummy.zig") });
    main_tests.root_module.addImport("pyconf", main_tests_mod);

    const run_main_tests = b.addRunArtifact(main_tests);
    test_step.dependOn(&run_main_tests.step);

    // Setup a library target to trick the Zig Language Server into providing completions for @import("pydust")
    const example_lib = b.addLibrary(.{
        .name = "example",
        .linkage = .dynamic,
        .root_module = b.createModule(.{
            .root_source_file = b.path("example/hello.zig"),
            .target = target,
            .optimize = optimize,
        }),
    });
    example_lib.root_module.link_libc = true;
    example_lib.root_module.addLibraryPath(.{ .cwd_relative = pythonLib });
    example_lib.root_module.linkSystemLibrary(pythonLibName, .{});
    example_lib.root_module.addRPath(.{ .cwd_relative = pythonLib });
    const example_lib_mod = b.createModule(.{ .root_source_file = b.path("pydust/src/pydust.zig") });
    example_lib_mod.addImport("ffi", addFfi(b, target, optimize, pythonInc));
    example_lib.root_module.addImport("pydust", example_lib_mod);
    example_lib.root_module.addImport(
        "pyconf",
        b.createModule(.{ .root_source_file = b.path("./pyconf.dummy.zig") }),
    );

    // Option for emitting test binary based on the given root source.
    // This is used for debugging as in .vscode/tasks.json
    const test_debug_root = b.option([]const u8, "test-debug-root", "The root path of a file emitted as a binary for use with the debugger");
    if (test_debug_root) |root| {
        main_tests.root_module.root_source_file = b.path(root);
        const test_bin_install = b.addInstallBinFile(main_tests.getEmittedBin(), "test.bin");
        b.getInstallStep().dependOn(&test_bin_install.step);
    }
}

fn getPythonIncludePath(
    b: *std.Build,
    python_exe: []const u8,
) ![]const u8 {
    const includeResult = try runProcess(b, &.{ python_exe, "-c", "import sysconfig; print(sysconfig.get_path('include'), end='')" });
    defer b.allocator.free(includeResult.stderr);
    return includeResult.stdout;
}

fn getPythonLibraryPath(b: *std.Build, python_exe: []const u8) ![]const u8 {
    const includeResult = try runProcess(b, &.{ python_exe, "-c", "import sysconfig; print(sysconfig.get_config_var('LIBDIR'), end='')" });
    defer b.allocator.free(includeResult.stderr);
    return includeResult.stdout;
}

fn getPythonLDVersion(b: *std.Build, python_exe: []const u8) ![]const u8 {
    const includeResult = try runProcess(b, &.{ python_exe, "-c", "import sysconfig; print(sysconfig.get_config_var('LDVERSION'), end='')" });
    defer b.allocator.free(includeResult.stderr);
    return includeResult.stdout;
}

fn runProcess(b: *std.Build, argv: []const []const u8) !std.process.RunResult {
    return std.process.run(b.allocator, b.graph.io, .{ .argv = argv });
}

fn addFfi(b: *std.Build, target: std.Build.ResolvedTarget, optimize: std.builtin.OptimizeMode, python_inc: []const u8) *std.Build.Module {
    const tc = b.addTranslateC(.{
        .root_source_file = b.path("pydust/src/ffi.h"),
        .target = target,
        .optimize = optimize,
    });
    tc.addIncludePath(.{ .cwd_relative = python_inc });
    tc.defineCMacro("Py_LIMITED_API", "0x030D0000");
    tc.defineCMacro("PY_SSIZE_T_CLEAN", null);
    return tc.createModule();
}
