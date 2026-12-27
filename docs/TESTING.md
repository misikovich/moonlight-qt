# Testing Moonlight

Pull requests run **Client tests** on Linux x64, Windows x64 and macOS Intel in parallel. A new push cancels the previous run for that PR. Each job builds from the checkout and reports its own result, even if another OS fails.

## Run locally

Install the [build dependencies](BUILDING.md) including Qt 6 with Qt Test, Python 3.9 or later, and the recursive submodules. On Windows and macOS, run the platform dependency setup from the build instructions first.

On Linux or macOS, put Qt's bin directory on PATH and run the following from the repository root.

```sh
python3 tests/run.py
```

On Windows, use an x64 Visual Studio developer prompt with the MSVC Qt bin directory and jom on PATH.

```bat
python tests\run.py
```

Use `-j 4` to limit the build to four jobs. Use `--no-build` to rerun an existing test binary without picking up source changes.

The runner uses a separate qmake build in `build/tests`. Only `CONFIG+=ci-tests` enables the test entry point. It loads the embedded QML with a temporary portable profile and uses Qt software rendering and SDL dummy devices. It bypasses discovery and the boot animation. The normal background update checks can still run.

## Read the evidence

Open the job log or download the artifact named for the OS and commit. Local runs write the same files in `build/tests/report`. The runner clears previous results, fails on a process error or a 90-second runtime timeout, and requires a JUnit report with no failures or skips.

- `results.xml` and `client.log` show each assertion failure and its source location.
- `home.png` and `preferences.png` show navigation with S and Escape. The test checks focus and rendered content.
- `menu.png` and `settings.png` show the Quick Menu. The test verifies that the panel changes, renders identically when reopened in the same run, then disappears. It also checks controller mapping, volume limits, key repeat, confirmation, cancel, Apply and Save.

These checks exercise the menu's returned actions. They never execute a force quit on a host. They do not compare images across OSes or against a previous release. Verify live reconnects, audio, physical input, hardware decoding, HDR and frame pacing separately with Sunshine.

## Measure build time

Use **Build** under Actions to run manual packaging. Compare the time from dispatch to the last completed job on the same ref, separating queue time from execution. Run twice to measure a cold cache and a warm cache. Check the compiler cache summaries and dependency cache hits before interpreting timings.

Windows builds the two architectures independently and checks the combined installer after both MSIs arrive. Debug symbols are split by architecture. Linux builds SDL, video, graphics and OpenSSL in parallel. Each chain caches only its staged install, keyed by its build script and the common setup scripts. Change the corresponding recipe to update a pinned dependency or invalidate its cache. Steam Link runs independently.

Two parallel Intel Mac jobs build separate x86_64 and arm64 DMGs and debug symbols. Each checks the executable and strips unused architectures from bundled libraries before signing. The arm64 build is cross-compiled. The client tests run on Intel, so Apple Silicon runtime behavior remains untested.
