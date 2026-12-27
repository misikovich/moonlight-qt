# Support debug and release builds from command line for CI
CONFIG += debug_and_release

# Test binaries are thrown away after the run.
ci-tests {
    QMAKE_CFLAGS_RELEASE -= $$QMAKE_CFLAGS_OPTIMIZE
    QMAKE_CXXFLAGS_RELEASE -= $$QMAKE_CFLAGS_OPTIMIZE
} else {
    CONFIG += force_debug_info
}

# Keep the linker and qmake probes on the native toolchain.
ML_COMPILER_CACHE = $$(ML_COMPILER_CACHE)
!isEmpty(ML_COMPILER_CACHE) {
    msvc {
        # sccache can only cache one translation unit per invocation.
        CONFIG += no_batch
        # Cache each object's debug data independently of the compiler PDB.
        QMAKE_CFLAGS_RELEASE_WITH_DEBUGINFO -= -Zi
        QMAKE_CXXFLAGS_RELEASE_WITH_DEBUGINFO -= -Zi
        QMAKE_CFLAGS_RELEASE_WITH_DEBUGINFO += -Z7
        QMAKE_CXXFLAGS_RELEASE_WITH_DEBUGINFO += -Z7
    }
    QMAKE_CC = $$ML_COMPILER_CACHE $$QMAKE_CC
    QMAKE_CXX = $$ML_COMPILER_CACHE $$QMAKE_CXX
}

# Disable asserts on release builds
CONFIG(release, debug|release) {
    DEFINES += NDEBUG
}

# Enable CFG, EHCont, PAC, and CET
*-msvc {
    QMAKE_CFLAGS += -guard:cf -guard:ehcont
    QMAKE_CXXFLAGS += -guard:cf -guard:ehcont
    QMAKE_LFLAGS += -guard:cf -guard:ehcont

    contains(QT_ARCH, x86_64) {
        QMAKE_LFLAGS += -cetcompat
    }

    contains(QT_ARCH, arm64) {
        QMAKE_CFLAGS += -guard:signret
        QMAKE_CXXFLAGS += -guard:signret
    }
}

# Enable ASan for Linux or macOS
#CONFIG += sanitizer sanitize_address

# Enable ASan for Windows
#QMAKE_CFLAGS += -fsanitize=address
#QMAKE_CXXFLAGS += -fsanitize=address
#QMAKE_LFLAGS += -incremental:no

# Propagate environment variable flags
QMAKE_CFLAGS   += $$(CFLAGS)
QMAKE_CXXFLAGS += $$(CXXFLAGS)
QMAKE_LFLAGS   += $$(LDFLAGS)
