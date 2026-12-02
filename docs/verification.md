# Verification

This page records what runs, what it proves, and what no test reaches. All
commands below were run on this host on 2026-12-02 with
`TMPDIR=/home/sifr/.cache/nebula-tmp`, serialised through
`/home/sifr/Workspaces/negative-build/bin/with-build-lock`.

Host: AMD Ryzen 7 7435HS, 16 threads, NVIDIA RTX 4060 Laptop, Linux 7.3.6-zen1,
glibc 2.44, Zig 0.17.1.

## Commands and results

```sh
zig build
zig build test --summary all
zig build test-e2e --summary all
zig build test-lifecycle --summary all
zig build -Doptimize=ReleaseSafe
zig build dist -Doptimize=ReleaseSafe
zig build standalone
```

Every command exited 0. The build summaries reported:

| Command | Result |
| --- | --- |
| `zig build test` | 30 of 30 tests passed |
| `zig build test-e2e` | 1 of 1 tests passed |
| `zig build test-lifecycle` | 6 of 6 tests passed |

Total: **37 tests passed**.

The e2e suite printed its checkpoints in order: hello, empty `ls`, spawn,
`run --wait`, capture, resize, split, `ls` with two panes, close, detach. The
lifecycle suite printed its six checkpoints: hijack refused, file preserved,
SIGTERM clean, environment preserved, stale socket reclaimed, restart.

`zig build standalone` printed:

```text
STANDALONE_OK: system libraries only, no Phantom at runtime
```

`ldd` on the built binary listed `linux-vdso.so.1`, `libm.so.6`, `libc.so.6`
and the ELF loader. `readelf -d` reported `NEEDED` entries for `libm.so.6`,
`libc.so.6` and `ld-linux-x86-64.so.2`.

A fresh clone of the repository was also built in `/tmp` with the same Zig and
succeeded, which covers the documented `git clone` followed by `zig build`
path and the package fetch from the pin in `build.zig.zon`.

The quick start was run as written: explicit `serve`, `hello`, `spawn`,
`run --wait`, `capture`, `close`, then `SIGTERM` through `lsof`. The scripted
shell in the pane stayed alive after the command, so `run --wait` reported
`[exit_code=-1]` while its output contained the command result. The socket was
gone half a second after `SIGTERM`. The auto-spawn path was run separately with
`PHANTOM_REX_SOCK` set and no `serve`: the first `spawn` started the engine,
`ls` listed the pane, and `SIGTERM` removed the socket.

## Test inventory

### Protocol: 17 tests

`src/mux/protocol.zig`, run as `nebula-protocol-tests` by `zig build test`.
These are pure request and reply tests with no socket and no process.

- Socket path precedence: environment override, then `XDG_RUNTIME_DIR`, then
  the documented fallback.
- Empty environment values fall through, and a buffer that cannot hold the
  runtime path returns an empty slice.
- `ls` serialises to one parseable object.
- `spawn` encodes columns, rows and the command array, and carries an optional
  `cwd` without corrupting the array.
- `send` escapes quotes, backslashes, newlines, tabs, control bytes and UTF-8
  byte for byte.
- `capture` toggles scrollback and omits `lines` when unset.
- `run` encodes `wait` and a single command string.
- `resize`, `close`, `attach` and `split` carry their pane ids.
- `Reply` reads `ok`, error text and pane id, and rejects an empty line.
- `firstAlivePane` skips dead panes, keeps engine order, and returns null for
  an empty or all-dead list.
- Attach and output events are recognised as events.

### Socket lifecycle unit: 9 tests

`src/lifecycle/socket.zig`, run as `nebula-socket-lifecycle-tests` by
`zig build test`.

- Policy for an absent path, a dead socket, a live listener, a regular file,
  and a directory, symlink, FIFO or unreadable path.
- `kindOf` separates absent, regular, directory and socket paths against the
  real filesystem, and treats a bound but closed listener as reclaimable.
- `kindOf` does not follow a symlink into a regular file.
- The lifetime lock admits one holder, refuses a second, and reports a missing
  directory instead of crashing.

### CLI: 4 tests

`tests/cli_test.zig`, run by `zig build test` against the built executable.

- `--help` exits 0, prints the usage line, and writes nothing to standard
  error.
- `--version` exits 0 and prints exactly `nebula 0.1.0`.
- An unknown command exits 2 with `nebula: unknown command`.
- `serve --socket <regular file>` exits 3, names the reason, and does not panic.

### Engine e2e: 1 test

`tests/e2e_test.zig`, run by `zig build test-e2e`. It starts the real binary on
a private socket under `/tmp` and drives the CLI for the whole lifecycle:
`hello`, empty `ls`, `spawn` of `/bin/sh` at 100 by 30, `run --wait` with a
marker, `capture` of the same marker, resize to 132 by 43, `split`, `ls` with
two panes, close both, and `detach`. It checks reply fields, pane id
distinctness, and that the engine survives closing its panes.

### Socket lifecycle e2e: 6 tests

`tests/lifecycle_test.zig`, run by `zig build test-lifecycle`, against the real
binary and real sockets.

- A second `serve` is refused with exit code 4 and does not disturb the first
  engine.
- `serve --socket <regular file>` exits 3 and leaves the file and its bytes
  intact.
- `SIGTERM` exits 0, removes the socket, and removes the lock file.
- A command that auto-spawns the engine passes `HOME` and a sentinel variable
  into the pane, and the engine can still be stopped by `SIGTERM`.
- A socket left by `SIGKILL` is reclaimed by the next `serve`, and the new
  engine answers `hello` with version 1.
- Two consecutive clean starts, `hello` calls and `SIGTERM` shutdowns work on
  the same path.

## What is not covered

These gaps are real. None of them is hidden behind a green suite.

- **`attach` has no live test.** The protocol suite parses an attach event and
  an output event, but no test attaches to a running pane, reads the replay
  buffer, or checks the event stream. Replay ring wraparound at 4 MiB is also
  untested.
- **`send` has no live test.** Only its JSON encoding is covered.
- **`cwd`, `capture --scrollback` and `capture -n` have no e2e test.** The
  request encoding is covered; the engine behaviour is not.
- **Natural pane exit is untested.** The e2e suite closes panes explicitly. No
  test checks how `ls` reports a pane whose program exited, or what happens to
  a pending `run --wait` when the pane dies first.
- **`run --wait` timeout and quiescence boundaries are untested.** The e2e case
  finishes well inside 300 ms of quiet. The 15 second ceiling and the
  `timed_out` flag have no test.
- **Multiple clients are untested.** No test runs two clients against one
  engine, attaches two clients to one pane, or checks interleaving.
- **No VT or grid conformance suite lives here.** The parser and grid come from
  Phantom. This repository tests the protocol and the engine lifecycle, not
  escape sequence coverage, wide characters, combining marks or alternate
  screen behaviour.
- **Memory and resource behaviour are untested.** There is no leak check, no
  sanitizer run, no long-running soak, and no measurement of the per-pane
  scrollback allocation.
- **Malformed CLI arguments are untested.** A missing operand returns a Zig
  error trace and exit 1 rather than a usage diagnostic.
- **Only Linux on x86_64 is tested.** The code uses Linux syscalls directly.
  CI runs on `ubuntu-24.04` with Zig 0.17.1 and runs the same five verification
  commands plus the standalone check. It has not run on any other platform.

## CI

`.github/workflows/ci.yml` installs Zig 0.17.1 on `ubuntu-24.04` with a pinned
SHA-256, then runs the build, the three test steps, the ReleaseSafe build and
the standalone check:

```sh
zig build
zig build test --summary all
zig build test-e2e --summary all
zig build test-lifecycle --summary all
zig build -Doptimize=ReleaseSafe
zig build standalone
```

The workflow triggers on pushes to `main` and on pull requests. It reads
contents only and publishes nothing.
