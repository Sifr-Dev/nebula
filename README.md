# Nebula

<p align="center"><img src="assets/brand/product.svg" alt="Nebula" width="64" height="64"></p>

**English** | [العربية](README.ar.md)

**A native terminal multiplexer and scriptable pane engine, built on Phantom.**

<p>
  <a href="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml"><img alt="CI" src="https://github.com/Sifr-Dev/nebula/actions/workflows/ci.yml/badge.svg"></a>
  <img alt="Zig 0.17.1" src="https://img.shields.io/badge/ZIG-0.17.1-ffb86b?logo=zig&logoColor=white">
  <img alt="Tests: 37 passing" src="https://img.shields.io/badge/TESTS-37_PASSING-39c5cf">
  <img alt="License: MIT" src="https://img.shields.io/badge/LICENSE-MIT-2ea043">
</p>

## What Nebula is

Nebula owns PTYs on a Linux host and serves them over a private Unix socket
with a versioned JSON-lines protocol. It runs headless. A client can spawn a
pane, split one from another, send bytes to it, run a command in it, capture
its text, resize it, attach to its output stream and close it.

The engine keeps a VT parser, a cell grid and 10,000 lines of scrollback for
each pane. It does not draw anything. Rendering, input, fonts and window
management belong to the client on the other end of the socket.

## Who it is for

- People who need real terminals inside scripts, CI jobs, editors and agents,
  and want them behind one small protocol instead of a screen-scraping layer.
- Terminal authors who want pane lifetime and PTY ownership outside their UI
  process.
- Anyone debugging a program that behaves differently without a TTY.

It is not a terminal you can sit in front of. For that, use Janus. Nebula is
the engine behind the panes.

## Where the boundaries are

| Project | Owns | Does not own |
| --- | --- | --- |
| Phantom | The Zig framework: PTY, VT parser, grid, terminal server and JSON, plus the UI and GPU modules used by applications. | Nebula's product behaviour, control socket, CLI and releases. It is a build-time package, not a runtime. |
| Janus | The GPU terminal: window, input, layout, fonts and rendering. | Pane lifetime and PTY ownership when it uses Nebula as its engine. |
| Nebula | PTYs, pane lifetime, the control socket, the JSON-lines contract and the CLI. | Any pixel, key binding, window, GPU context or layout tree. |

Phantom is pinned in `build.zig.zon` at commit `b4aed7a` (Phantom 0.2.0) and
consumed as a build-time package:

```zig
.phantom = .{
    .url = "git+https://github.com/Sifr-Dev/Phantom#b4aed7ab9b54636d9949161b4ebf282c683f3b56",
    .hash = "phantom-0.2.0-MNCQvL0SEQD9v8JILz5IWac64DtM1yqI8VutznzQlhLZ",
},
```

`build.zig` imports `phantom-term` from that package and compiles it into the
`nebula` executable. Nothing installs, links or spawns Phantom at runtime.
`ldd` on the binary shows the C runtime, libm, the ELF loader and the kernel
vDSO.

The protocol in `src/mux/protocol.zig` is the contract between a terminal and
the engine. The CLI builds every request through that module, so the engine and
its reference client speak one dialect. A terminal such as Janus sits on the
other side: it owns the window and the rendering, and drives panes over this
socket. The engine's `hello` reply still names the wire as `phantom-rex` at
version 1, and the environment override is still `PHANTOM_REX_SOCK`.

## Build

Requirements: Zig 0.17.1, Linux with PTYs, git and `lsof`. There is no Phantom
checkout, installation or service to prepare.

```sh
git clone https://github.com/Sifr-Dev/nebula.git nebula
cd nebula
zig build
```

That fetches the pinned Phantom package and writes `zig-out/bin/nebula`. For a
ReleaseSafe binary:

```sh
zig build dist -Doptimize=ReleaseSafe
```

`zig build standalone` proves the built binary has no framework library at
runtime. It exits 0 only when `ldd`, `readelf -d` and the dynamic symbol table
show system libraries and no Phantom object.

## Quick start

These commands were run on this host, in this order. `--socket` must follow the
subcommand immediately.

```sh
./zig-out/bin/nebula serve --socket /tmp/nebula.sock &
./zig-out/bin/nebula hello --socket /tmp/nebula.sock
./zig-out/bin/nebula spawn --socket /tmp/nebula.sock -- /bin/sh
./zig-out/bin/nebula run --socket /tmp/nebula.sock --wait 1 "printf 'nebula %s\n' ok"
./zig-out/bin/nebula capture --socket /tmp/nebula.sock 1
./zig-out/bin/nebula close --socket /tmp/nebula.sock 1
```

`hello` answers with the wire identity:

```json
{
  "ok": true,
  "server": "phantom-rex",
  "version": 1
}
```

`spawn` returns the pane id:

```json
{
  "ok": true,
  "id": 1
}
```

`run --wait` prints the visible screen at quiescence, which includes the prompt,
the command and its output. The shell in the pane is still alive, so
`exit_code` is `-1`. The engine reports the pane process status only when the
pane process itself exits.

Stop the engine when you are done. This sends `SIGTERM`, which kills the panes,
closes the clients, unlinks the socket and releases the lock:

```sh
kill -TERM "$(lsof -t /tmp/nebula.sock)"
```

Any client command can start the engine on its own. This is the shorter path
when you do not need to watch the server:

```sh
export PHANTOM_REX_SOCK=/tmp/nebula-auto.sock
./zig-out/bin/nebula spawn -- /bin/sh
./zig-out/bin/nebula ls
kill -TERM "$(lsof -t /tmp/nebula-auto.sock)"
```

Without `PHANTOM_REX_SOCK`, the socket lives at
`$XDG_RUNTIME_DIR/phantom-rex.sock`. With neither variable set, the fallback is
`/run/user/1000/phantom-rex.sock`, which assumes uid 1000.

## Control surface

Every request is one JSON object on one line and every reply is one JSON object
on one line. The operations are `hello`, `ls`, `spawn`, `split`, `send`,
`capture`, `run`, `resize`, `close`, `attach` and `detach`. Replies carry `ok`
and, on failure, `error`. `attach` sends one attach event and then streams
`output`, `exit` and `resize` events. `run --wait` holds its reply until the
pane goes quiet, the pane exits, or 15 seconds pass.

The CLI is a reference client for that protocol, not a separate API. Anything
that can open a Unix socket and write a line of JSON can drive the engine. The
full request and reply fields are in
[docs/architecture.md](docs/architecture.md).

## Verification

```sh
zig build test --summary all            # 30 tests
zig build test-e2e --summary all        # 1 test
zig build test-lifecycle --summary all  # 6 tests
zig build -Doptimize=ReleaseSafe
zig build standalone
```

I ran these on an AMD Ryzen 7 7435HS with an RTX 4060 Laptop, Linux 7.3.6-zen1
and Zig 0.17.1. All commands exited 0. The totals are 17 protocol tests, 9
socket lifecycle unit tests, 4 CLI tests, 1 real-engine e2e test and 6 real
socket lifecycle tests, for **37 tests passed**.

The e2e suite starts the compiled binary on a real Unix socket and drives
spawn, run, capture, resize, split, close and detach. The lifecycle suite
covers a live-engine hijack refusal, preservation of a regular file named by
`--socket`, clean `SIGTERM`, environment inheritance in auto-spawned panes,
stale socket reclaim after `SIGKILL` and restart on the same path. The tests
need no display, compositor or GPU.

The test inventory, the exact counts and the uncovered paths are in
[docs/verification.md](docs/verification.md).

## What it does not do

- It does not open a window, create a GPU context, draw text or handle input.
  Janus does that. Nebula returns text and raw terminal bytes.
- It does not run on macOS, BSD or Windows. It uses Linux syscalls and local
  PTYs.
- It does not persist sessions. When the engine exits, its panes die and the
  scrollback is gone. `detach` releases one client, not the session.
- It does not lay panes out. There is no split tree, focus order, tabs or
  workspace. `split` creates a pane at the source size and reports `split_of`.
- It does not carry color or attributes in `capture`. The text copy is plain
  text with trailing spaces removed.
- It does not speak TCP, SSH or TLS. The socket is local and chmod `0600`, and
  filesystem access is the only access control.
- It does not ship through a package registry. Build it from source.
- It does not use the product name on the wire. Clients must expect
  `phantom-rex` and `PHANTOM_REX_SOCK` in version 1.

The edge cases behind these statements, including memory per pane, resize
behaviour and CLI argument rules, are in [docs/limits.md](docs/limits.md).

## Documentation

- [docs/architecture.md](docs/architecture.md): process and session model, pane
  model, layout, scripting surface, GPU path and the Phantom dependency.
- [docs/verification.md](docs/verification.md): commands, test inventory and
  what is not covered.
- [docs/limits.md](docs/limits.md): platform, persistence, memory, protocol and
  security limits.
- [docs/ar/](docs/ar/): Arabic editions of the three documents, one page per
  English page.

<p align="center"><picture><source media="(prefers-color-scheme: light)" srcset="assets/brand/lockup-horizontal-light.svg"><img src="assets/brand/lockup-horizontal-dark.svg" alt="Sifr" width="240"></picture><br><sub><a href="https://sifr.is-a.dev/p/nebula/">Nebula</a> · part of <a href="https://sifr.is-a.dev">Sifr</a> · <a href="assets/brand/README.md">Brand assets</a></sub></p>

## License

MIT. See [LICENSE](LICENSE).

Copyright (c) 2026 Mohamed Salahy.
