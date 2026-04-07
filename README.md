# Nebula

<img src="assets/negative-mark.svg" alt="Negative" width="64" height="64">

**English** | [العربية](README.ar.md)

A native terminal multiplexer and scriptable pane engine built on Phantom.

<p>
  <a href="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Zig 0.17.1" src="https://img.shields.io/badge/ZIG-0.17.1-ffb86b?logo=zig&logoColor=white">
  <img alt="Tests: 37 passing" src="https://img.shields.io/badge/TESTS-37_PASSING-39c5cf">
  <img alt="License: MIT" src="https://img.shields.io/badge/LICENSE-MIT-2ea043">
</p>

> **Framework dependency:** Phantom (`Sifr-Dev/Phantom`), consumed as a
> build-time package pinned in `build.zig.zon` at commit `cfc3684`
> (Phantom 0.2.0). The framework modules are compiled into the binary; nothing
> installs, links or spawns Phantom at runtime. The product name and repository slug are unchanged.

## What it is

Nebula owns PTYs, serves a JSON-lines control protocol over a private Unix
socket, and supports pane creation, splitting, execution, capture, resizing,
attachment and closing. It is a separate product from Janus: Janus is the
GPU-native terminal that keeps panes in-process; Nebula is the engine you can
drive from scripts and other clients.

The current server implementation is Phantom's `term.server` module, compiled into
the `nebula` executable. A future product decision may move that code into this
repository while preserving the version-1 wire contract.

## Current capabilities

- **Versioned JSON-lines protocol** — `src/mux/protocol.zig`; request encoding and
  reply parsing covered by `nebula-protocol-tests` (17 tests) in `zig build test`.
- **Pane engine over a Unix socket** — spawn, split, send, run/wait, capture,
  resize, list, close and attach; `tests/e2e_test.zig` starts the real binary and
  drives all of them (`MUX_E2E_SPAWN_OK`, `MUX_E2E_CAPTURE_OK`,
  `MUX_E2E_ATTACH_STREAM_OK`).
- **Safe socket lifecycle** — `src/lifecycle/socket.zig` refuses a live listener,
  reclaims a dead socket, refuses regular files/directories/symlinks/FIFOs, and
  holds an advisory `flock` so two engines cannot race. `nebula-socket-lifecycle-tests`
  (9 tests) plus `tests/lifecycle_test.zig` (6 tests) cover refusal, reclaim and
  clean restart over real sockets.
- **CLI** — `src/main.zig`: `serve`, `ls`, `spawn`, `split`, `send`, `capture`,
  `run`, `resize`, `close`, `attach`, `hello`, `detach`; `tests/cli_test.zig`
  (4 tests) drives the built executable.
- **Standalone binary** — `zig build dist` installs `zig-out/bin/nebula` with
  the framework compiled in; no separate Phantom runtime is required.
- **Graceful shutdown** — `SIGTERM`, `SIGINT` and `SIGHUP` kill panes, close
  clients, and unlink the socket so a stopped engine never leaves a live-looking
  path (`tests/lifecycle_test.zig`).

## Quick start

```sh
git clone https://github.com/Sifr-Dev/nebula.git nebula
cd nebula
zig build                       # fetches Phantom from the pin in build.zig.zon
zig build dist -Doptimize=ReleaseSafe

./zig-out/bin/nebula serve --socket /tmp/nebula.sock &
./zig-out/bin/nebula spawn -- /bin/sh
./zig-out/bin/nebula ls
./zig-out/bin/nebula capture 1
./zig-out/bin/nebula close 1
```

Requirements: Zig 0.17.1, a Unix-like system with PTYs. The tests need no
display, compositor or GPU. No Phantom checkout or installation is needed:
`zig build` fetches the pinned package.

## Phantom dependency

Phantom is a build-time Zig package, not a sibling checkout and not a runtime.
`build.zig.zon` pins the released commit:

```zig
.phantom = .{
    .url = "git+https://github.com/Sifr-Dev/Phantom#cfc3684d99c967220ff4cf9d0cdb9874833bc878",
    .hash = "phantom-0.2.0-MNCQvL0SEQC4TRxD0xep3cPDqch8lXQxxq7cygW6dH9G",
},
```

The `git+https` form is deliberate: a checkout puts `build.zig.zon` at the package
root, whereas a GitHub `archive/<sha>.tar.gz` download wraps everything in a
`Phantom-<sha>/` directory, which Zig treats as a package without a manifest.

`build.zig` consumes the dependency through the package graph:

```zig
const phantom = b.dependency("phantom", .{ .target = target, .optimize = optimize });
const term = phantom.module("phantom-term"); // also: "phantom", "phantom-audio"
```

Nebula imports `phantom-term` for the `term.server` pane engine. The module is
compiled into `nebula`; `ldd` shows only libc, libm and the ELF loader
(`zig build standalone` enforces this).

For local development against an unpacked Phantom checkout, override the
dependency temporarily — do not commit it:

```sh
zig fetch --save=phantom ../Phantom
zig build && zig build test
git checkout build.zig.zon      # restore the pinned release dependency
```

## Verification

Run on this host (Ryzen 7 7435HS, RTX 4060 Laptop, Linux, Zig 0.17.1):

```sh
zig build
zig build test --summary all
zig build test-e2e --summary all
zig build test-lifecycle --summary all
zig build -Doptimize=ReleaseSafe
zig build standalone            # ldd/NEEDED proof: system libraries only
```

Observed: all commands exit 0. Test totals: **37 tests passed** —
protocol 17, socket lifecycle unit 9, CLI 4, real-engine e2e 1, real socket
lifecycle e2e 6. The e2e suite starts the actual compiled binary and a real
Unix socket.

## Architecture

```
src/main.zig              CLI: serve, ls, spawn, split, send, capture, run, resize,
                          close, attach, hello, detach; auto-spawns the server
src/mux/protocol.zig      version-1 request/reply encoding and parsing
src/lifecycle/socket.zig  socket path classification, flock, refusal/reclaim rules
tests/cli_test.zig        drives the built executable
tests/e2e_test.zig        real engine over a real socket
tests/lifecycle_test.zig  refusal, reclaim, SIGTERM shutdown and restart
```

The pane server itself is `term.server` from the Phantom framework; the CLI and
wire contract are this repository's code.

## Control-socket lifecycle

The socket is a control surface: anything that can connect to it can drive panes.
`serve` therefore makes an explicit start-up decision instead of unlinking
whatever is at the configured path.

| What is at the path | What `serve` does |
| --- | --- |
| Nothing | Binds and serves. |
| A socket with no listener behind it | Unlinks the dead socket, then binds. |
| A socket with a live listener | **Refuses**; a running engine is never hijacked. |
| A regular file, directory, symlink, FIFO or device | **Refuses**; never deletes a path it did not create. |

Exit codes: `3` unsafe socket path, `4` address already in use, `5` could not
take the lifetime lock, `2` generic usage error.

## Limitations

- The server implementation comes from Phantom's `term.server`; it has not yet been
  moved into this repository.
- `src/main.zig` retains the legacy `rex` entrypoint internally while producing a
  `nebula` executable; the CLI is not yet declared a fully stable product surface.
- The wire identity is `phantom-rex` and `PHANTOM_REX_SOCK`; clients built
  against the previous identity need a versioned migration.
- No Windows or remote-TCP transport; Unix sockets and local PTYs only.
- No automated pane-content rendering test (the engine is text/capture oriented).

## Roadmap (NOT IMPLEMENTED)

- Move the pane server implementation from Phantom into Nebula behind the same
  protocol contract.
- A versioned CLI/identity migration from the legacy `rex` names.
- A stable, documented protocol version and client library.
- Remote transport and session persistence.

## License

MIT — see `LICENSE`.
