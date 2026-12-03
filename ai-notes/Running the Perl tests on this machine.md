# Running the Perl tests on this machine

Run these from the top directory,
so that the dev shell's hook writes `subprojects/nix-perl/.version` in the right place.
They need a `build` directory that `mesonConfigurePhase` set up
(see `subprojects/hydra-manual/src/hacking.md`).

First build the Rust binaries.
Most tests run them (the evaluator, queue runner, builder, and others)
from `target/debug` on their `PATH`,
and `meson test` doesn't build them.
`meson compile` runs `cargo build --workspace` every time:

	nix develop -c meson compile -C build

Run one test file, with its path relative to `subprojects/hydra-tests`:

	nix develop -c meson test -C build --test-args=Hydra/Controller/Jobset/evals.t testsuite

Meson prints the counts `Ok:` and `Fail:`.
yath's output is in `build/meson-logs/testlog.txt`.
Its `( FAILED )` lines name the test files that failed,
and its `[  FAIL  ]`, `Failed test`, and `< REASON >` lines say why.
yath retries a failed file twice (`--retry 2` in `test.pl`),
so a file that passed on a retry can still have `[  FAIL  ]` lines.
A file that passes on its first try doesn't list its assertions.

On 2026-12-03, on xclank with a load average of about 50 on 32 cores,
`queue-runner/gc-during-build.t` ("submit failed: 500 read timeout")
and `queue-runner/builder-substitutes-inputs.t` failed with fresh binaries,
and the web tests passed.
