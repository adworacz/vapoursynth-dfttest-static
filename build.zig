const std = @import("std");

pub fn build(b: *std.Build) void {
    const upstream = b.dependency("dfttest", .{});
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    const is_x86 = target.result.cpu.arch == .x86_64;

    const strip = b.option(bool, "strip", "Enable debug symbol stripping (default true if ReleaseFast else false)") orelse
        (optimize == .ReleaseFast);
    const pic = b.option(bool, "pic", "Enable PIC (position independent code) (default true)") orelse true;

    const fftw = b.dependency("fftw", .{
        .target = target,
        .optimize = optimize,
        .precision = .single,
        .threads = true,
    });
    const fftw_lib = fftw.artifact("fftw3f");

    const mod = b.addModule("dfttest", .{
        .target = target,
        .optimize = optimize,

        .link_libc = true,
        .link_libcpp = true,
        .strip = strip,
        .pic = pic,
    });

    mod.linkLibrary(fftw_lib);
    mod.addIncludePath(upstream.path("DFTTest"));

    // Plugin isn't using API V4 yet
    // const vs_include_path = b.run(&.{ "python", "-c", "import vapoursynth as vs; print(vs.get_include(), end='')" });
    // mod.addIncludePath(.{ .cwd_relative = vs_include_path });

    // Include API V3 headers for now
    mod.addIncludePath(b.path("include"));

    mod.addCSourceFiles(.{
        .root = upstream.path("DFTTest"),
        .files = generic_sources,
    });

    if (is_x86) {
        mod.addCMacro("DFTTEST_X86", "");

        //SSE2 is baseline so compile in directly
        mod.addCSourceFiles(.{
            .root = upstream.path("DFTTest"),
            .files = x86_64_sources,
        });

        // AVX2-specific module
        const avx2_mod = b.addModule("avx2", .{
            // Force the compiler to target haswell when compiling the AVX2 code
            .target = b.resolveTargetQuery(.{
                .os_tag = target.result.os.tag,
                .cpu_arch = target.result.cpu.arch,
                .abi = target.result.abi,
                .cpu_model = target.query.cpu_model,
                // Add explicit AVX2 features since the actual code is selected at runtime.
                .cpu_features_add = std.Target.x86.featureSet(&[_]std.Target.x86.Feature{ .avx2, .fma }),
                // .cpu_model = .{ .explicit = &std.Target.x86.cpu.haswell },
            }),
            .optimize = optimize,
            .link_libc = true,
            .link_libcpp = true,
            .pic = pic,
            .strip = strip,
        });

        // AVX512-specific module
        const avx512_mod = b.addModule("avx2", .{
            // Force the compiler to target haswell when compiling the AVX2 code
            .target = b.resolveTargetQuery(.{
                .os_tag = target.result.os.tag,
                .cpu_arch = target.result.cpu.arch,
                .abi = target.result.abi,
                .cpu_model = target.query.cpu_model,
                .cpu_features_add = std.Target.x86.featureSet(&[_]std.Target.x86.Feature{ .avx512f, .avx512vl, .avx512bw, .avx512dq, .fma, .evex512 }),
            }),
            .optimize = optimize,
            .link_libc = true,
            .link_libcpp = true,
            .pic = pic,
            .strip = strip,
        });

        avx2_mod.addCMacro("DFTTEST_X86", "1");
        avx512_mod.addCMacro("DFTTEST_X86", "1");

        avx2_mod.addIncludePath(upstream.path("DFTTest/VCL2"));
        avx512_mod.addIncludePath(upstream.path("DFTTest/VCL2"));
        avx2_mod.addIncludePath(b.path("include"));
        avx512_mod.addIncludePath(b.path("include"));

        avx2_mod.linkLibrary(fftw_lib);
        avx512_mod.linkLibrary(fftw_lib);

        avx2_mod.addCSourceFiles(.{
            .root = upstream.path("DFTTest"),
            .files = avx2_sources,
        });
        avx512_mod.addCSourceFiles(.{
            .root = upstream.path("DFTTest"),
            .files = avx512_sources,
        });

        mod.linkLibrary(b.addLibrary(.{
            .name = "avx2",
            .root_module = avx2_mod,
            .linkage = .static,
        }));

        mod.linkLibrary(b.addLibrary(.{
            .name = "avx512",
            .root_module = avx512_mod,
            .linkage = .static,
        }));
    }

    const lib = b.addLibrary(.{
        .name = "dfttest",
        .root_module = mod,
        .linkage = .dynamic,
    });

    b.installArtifact(lib);
}

const generic_sources: []const []const u8 = &.{
    "DFTTest.cpp",
};

const x86_64_sources: []const []const u8 = &.{
    "DFTTest_SSE2.cpp",
    "VCL2/instrset_detect.cpp",
};

const avx2_sources: []const []const u8 = &.{
    "DFTTest_AVX2.cpp",
};

const avx512_sources: []const []const u8 = &.{
    "DFTTest_AVX512.cpp",
};
