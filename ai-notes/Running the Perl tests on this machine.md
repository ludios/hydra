# Running the Perl tests on this machine

Run one test file from the top directory,
with its path relative to `subprojects/hydra-tests`:

	cd build && nix develop -c meson test --test-args=Hydra/Controller/Jobset/evals.t testsuite

yath's output is in `build/meson-logs/testlog.txt`.
Find failures with `rg '\[  FAIL  \]'`;
a passing run lists no assertions.

The queue-runner tests run the Rust binaries in `target/debug`,
which meson doesn't build.
Build them with `nix develop -c cargo build` before trusting a failure there.
On 2026-12-03, with binaries from before db272866,
`queue-runner/builder-substitutes-inputs.t` (which checks db272866)
and `queue-runner/gc-during-build.t` failed.
