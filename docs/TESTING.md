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

The runner uses a separate qmake build in `build/tests`. Only `CONFIG+=ci-tests` enables the test entry point. It loads the embedded QML with a temporary portable profile in English and uses Qt software rendering and SDL dummy devices. It bypasses discovery and the boot animation.

There are two suites, each in its own process and profile:

- `client` (`tests/client.cpp`) starts without any PC and checks navigation and the Quick Menu.
- `regressions` (`tests/regressions.cpp`) starts with one saved PC. Each check stands for a bug that Moonlight had before.

The runner also fails if a text of the interface has no Norwegian translation, or if `scripts/generate-dmg.sh` would sign a disk image with a certificate that nobody asked for. The second check replaces the build tools with stand-ins, so it signs nothing. It doesn't run on Windows.

The tests must never reach a real host. On macOS, `sandbox-exec` limits the client to connections on the same machine and protects the settings of the installed Moonlight. On Linux, `unshare` does the same for the network if the system allows it. The runner tries to connect to another machine first and prints whether that is blocked. Use `--require-sandbox` to stop if it can't be. There is no sandbox on Windows. The regression suite stops at once if its settings aren't in the temporary profile.

## Read the evidence

Open the job log or download the artifact named for the OS and commit. Local runs write the same files in `build/tests/report`, with one folder for each suite. The runner clears previous results, fails on a process error or a 90-second runtime timeout, and requires a JUnit report with no failures or skips.

- `results.xml` and `client.log` show each assertion failure and its source location.
- `home.png` and `preferences.png` show navigation with S and Escape. The test checks focus and rendered content.
- `menu.png` and `settings.png` show the Quick Menu. The test verifies that the panel changes, renders identically when reopened in the same run, then disappears. It also checks controller mapping, volume limits, key repeat, confirmation, cancel, Apply and Save.

These checks exercise the menu's returned actions. They never execute a force quit on a host. They do not compare images across OSes or against a previous release. Verify live reconnects, audio, physical input, hardware decoding, HDR and frame pacing separately with Sunshine.

## Check the tests themselves

Passing tests only help if they fail when something breaks. This puts bugs from the past back, one at a time, and checks that the tests notice:

```sh
python3 tests/eval/run.py                      # all of them
python3 tests/eval/run.py page-flashes         # only this one
python3 tests/eval/run.py --repeat 5           # first look for tests that fail at random
```

It works in a copy in `build/eval`, including uncommitted changes, and needs macOS or Linux. The unchanged code has to pass first. A bug is only caught if the test meant for it fails with the text in `because`. The command fails if a bug is missed or a patch doesn't apply anymore. Results are in `build/eval/results.json`, and the output of each run is in `build/eval/logs`.

To run it on GitHub, start **Client tests** under Actions with **Score the tests** checked.

Run it after changing the tests or the code that they cover. When you fix a bug:

1. Write a test in `tests/regressions.cpp` that fails without the fix.
2. Save the reverse of the fix as `tests/eval/bugs/<id>.patch`. If the fix is commit `abc123`, use `git show -R abc123 -- app ':!*.qm' ':!*.ttf'`. Git can't apply binary files this way.
3. Add it to `cases` in `tests/eval/cases.json`. If it can't be tested this way, add it to `gaps` and say why.

Cases with `variant_of` never shipped. They bring a similar bug back in another way, and were added because the tests missed them at first. Writing such a variant without looking at the test is a good way to find out whether the test is any good.

If a patch is stale because the code changed, write it again so that it still causes the same bug. Don't delete it to get a better score.

The score covers bugs that are already known. It says nothing about new kinds of bugs, and the `gaps` still need a person, a real display or a real host.

## Measure build time

Use **Build** under Actions to run manual packaging. Compare the time from dispatch to the last completed job on the same ref, separating queue time from execution. Run twice to measure a cold cache and a warm cache. Check the compiler cache summaries and dependency cache hits before interpreting timings.

Windows builds the two architectures independently and checks the combined installer after both MSIs arrive. Debug symbols are split by architecture. Linux builds SDL, video, graphics and OpenSSL in parallel. Each chain caches only its staged install, keyed by its build script and the common setup scripts. Change the corresponding recipe to update a pinned dependency or invalidate its cache. Steam Link runs independently.

Two parallel Intel Mac jobs build separate x86_64 and arm64 DMGs and debug symbols. Each checks the executable and strips unused architectures from bundled libraries before signing. The arm64 build is cross-compiled. The client tests run on Intel, so Apple Silicon runtime behavior remains untested.
