# Architecture

**English** | [العربية](ar/architecture.md)

Nebula is one engine process, one Unix socket and a flat set of panes. A
terminal such as Janus is a client: it sends requests and draws the result.
This document describes what the engine owns, how the wire contract frames it,
and where Phantom, Janus and Nebula stop.

## Process and session model

`nebula serve` creates one session. The session is the process: there is no
separate session store and no state on disk beyond the control socket and its
lock file.

The process runs a single-threaded `poll(2)` loop over:

- the listening Unix socket;
- every accepted client connection;
- every pane's PTY master.

A session ends when the process exits. Panes are children of that process and
die with it. There is no detach-and-resume of a session. `detach` ends a
client's attachment to one pane; it does not keep a session alive after the
engine is gone.

Client commands start the engine when it is not running. Before any request the
CLI probes the socket and, on failure, forks a child that calls `setsid()`,
redirects standard input, output and error to `/dev/null`, and executes the same
binary as `serve --socket <path>`. The parent polls the socket for up to three
seconds. The child inherits the caller's environment, so `HOME`, `PATH`,
`XDG_RUNTIME_DIR` and locale reach programs started in panes.

`SIGTERM`, `SIGINT` and `SIGHUP` flip the server's `running` flag. The poll loop
finishes its current iteration, then `deinit` kills pane processes, closes
clients, closes and unlinks the socket, and releases the lifetime lock.

## Pane model

A pane is a PTY plus the state needed to serve text over the wire:

| Field | Purpose |
| --- | --- |
| `id` | Monotonic `u32`, starting at 1. Ids are not reused inside a process. |
| `pty` | Master and slave descriptors, child pid, exit status. |
| `parser` | VT parser state for this pane. |
| `grid` | Cells, cursor, scroll region, alternate screen and scrollback. |
| `title` | Last OSC title set by the program, capped at 256 bytes. |
| `alive` | Cleared when the PTY reaches EOF or the child is reaped. |
| `zombie` | Set by `close`; the pane is swept after the poll iteration. |
| `replay` | Raw output ring for `attach`, capped at 4 MiB. |
| `wait` | Pending `run --wait` request, its deadline and target client. |

`spawn` opens a PTY with `openpty`, forks, calls `login_tty`, then `execvp`
with the caller's environment. The command is an argv array; the CLI passes it
through unchanged. The protocol also accepts an optional `cwd`, which the CLI
does not expose.

Each pane allocates 10,000 scrollback lines up front, independent of how much
output it produces. At 100 columns and 16 bytes per cell that is roughly 16 MB
per pane. Memory use is therefore a function of pane count and column width,
not of output volume.

`split` creates a new pane with the same column and row count as the source
pane and reports `split_of` in the reply. It does not modify a layout tree,
because the engine has none.

Panes that exit on their own stay in `ls` with `alive: false` until they are
closed. Panes closed through the protocol are marked `zombie`, reported as not
alive, and removed after the current poll iteration.

### Run and capture

`run` writes the command string to the PTY followed by a newline. It does not
quote, parse or wrap the command; the program in the pane receives exactly the
bytes sent. With `wait: true` the engine holds the reply until one of three
conditions:

- output has been quiet for 300 ms;
- the pane process has exited;
- 15 seconds have passed.

The reply contains the visible screen as plain text, an `exit_code` and a
`timed_out` flag. `exit_code` is the pane process status when that process has
exited. While a shell is still alive it is `-1`, even if the command the shell
just ran succeeded. `run --wait` reads the screen, not a command result object.

`capture` returns plain text from the visible screen, optionally including
scrollback, optionally trimmed to the last `lines` lines. Trailing spaces are
removed and attributes are not represented. Color, bold, underline and cursor
position are lost in the text copy.

### Attach

`attach` binds one client connection to one pane. The first reply is an attach
event with `cols`, `rows`, `alive` and a base64 copy of the raw output ring.
After that the server streams events on the same connection:

| Event | Payload |
| --- | --- |
| `output` | `pane`, base64 `data` for bytes just read from the PTY |
| `exit` | `pane`, when the PTY reaches EOF |
| `resize` | `pane`, `cols`, `rows` after a successful resize |

The stream is raw terminal output, not a rendered screen. A client that wants
pixels must run the bytes through its own VT parser and renderer. `detach`
clears the attachment and keeps the pane running. The CLI's `attach` prints the
attach reply line first, then decodes `output` events and writes the raw bytes
to standard output.

## Layout

Nebula has no layout engine. It stores columns and rows per pane and nothing
else: no rectangles, no split tree, no focus, no tabs, no z-order.

The client owns layout. Janus can place panes on screen however it wants, and a
script can ignore geometry entirely. `split` is a convenience for callers that
want a new pane at the same size as an existing one; the engine does not record
a relationship between the two panes.

`resize` changes the PTY window size and recreates the pane's grid at the new
dimensions. Prior cells and scrollback are discarded, and the parser state is
reset. The program in the pane receives `SIGWINCH` and is expected to repaint.
Attached clients receive a `resize` event so their mirrors can follow. A resize
to smaller dimensions cannot recover lines that no longer fit.

## Scripting surface

The scripting surface is the control socket. Everything the CLI does is one
JSON object per line followed by `\n`. Replies are one JSON object per line,
except for `run --wait` (reply deferred until quiescence or timeout) and
`attach` (one reply followed by a stream of events).

Requests carry `op` and operation fields:

| Request | Fields | Reply |
| --- | --- | --- |
| `hello` | none | `ok`, `server`, `version` |
| `ls` | none | `ok`, `panes` with `id`, `title`, `alive`, `cols`, `rows` |
| `spawn` | `cols`, `rows`, `cmd` array, optional `cwd` | `ok`, `id` |
| `split` | `pane`, `cols`, `rows`, `cmd` array | `ok`, `id`, `split_of` |
| `send` | `pane`, `data` string | `ok` |
| `capture` | `pane`, optional `scrollback`, optional `lines` | `ok`, `pane`, `text` |
| `run` | `pane`, `cmd` string, `wait` | `ok`, `pane`; with `wait`, also `output`, `exit_code`, `timed_out` |
| `resize` | `pane`, `cols`, `rows` | `ok`, `cols`, `rows` |
| `close` | `pane` | `ok` |
| `attach` | `pane` | attach event, then the event stream |
| `detach` | none | `ok` |

Failures are `{"ok":false,"error":"..."}`. The engine uses short reasons such
as `bad json`, `unknown op`, `missing cmd`, `no such pane`, `pane dead` and
`write failed (pane dead?)`.

`hello` reports the wire identity and version:

```json
{"ok":true,"server":"phantom-rex","version":1}
```

`phantom-rex` is the shipped identity, not the product name. It is also the
socket basename and the name inside the environment variable
`PHANTOM_REX_SOCK`. Changing either would be a wire change for every existing
client.

### Socket path and permissions

The client resolves the socket path in this order:

1. `PHANTOM_REX_SOCK`, when set and non-empty;
2. `$XDG_RUNTIME_DIR/phantom-rex.sock`;
3. `/run/user/1000/phantom-rex.sock`.

The last fallback assumes uid 1000. Set the environment variable on any other
account.

`serve` chmods the bound socket to `0600`. There is no further authentication:
access is filesystem access to that path. The address is limited to 107 bytes,
the usable length of a Unix socket path.

### Start-up policy

The engine never unlinks a path it did not create. Before binding it asks the
kernel what is at the path, without following a final symlink, and then tries a
non-blocking connection to decide whether a listener is behind it.

| What is at the path | What `serve` does |
| --- | --- |
| Nothing | Binds and serves. |
| A socket with no listener | Unlinks the dead socket and binds. |
| A socket with a live listener | Refuses with exit code 4. |
| A regular file, directory, symlink, FIFO or device | Refuses with exit code 3. |

After the first observation the engine takes an exclusive `flock` on
`<socket>.lock` and observes the path again under the lock. The lock closes the
race between two engines starting at the same instant and is released only
after the socket is closed and unlinked. Because `flock` belongs to the open
file description, the kernel drops it when the process dies, including after
`SIGKILL`. A leftover `.lock` file is inert.

Exit codes: `2` usage error, `3` unsafe path, `4` address in use, `5` lock not
acquired.

### CLI as a reference client

`src/main.zig` implements the operations on top of the same request builders
that a terminal uses. Two argument rules are part of the current CLI rather
than the wire protocol:

- `--socket PATH` must appear immediately after the subcommand. It is consumed
  before any operation-specific argument.
- `run` joins its remaining arguments with spaces into one command string, so
  quoting is the caller's responsibility.

The CLI prints pretty JSON for structured replies, raw text for `capture`, and
decoded bytes for `attach`. `run --wait` prints the screen plus an
`[exit_code=N]` line on standard error.

## GPU path

Nebula has no GPU path. It never opens a display connection, creates a Vulkan
instance, loads a font atlas, reads input events or presents a frame. The
engine's `main` reaches `phantom-term` only through `server`, `pty` and `json`.

The module root of `phantom-term` also re-exports Phantom's runtime, input, UI,
widgets, layout, text atlas and GPU text modules, so those declarations are in
the module graph. No engine code path calls them. The standalone check enforces
the runtime side of the boundary: the built binary's `NEEDED` entries are
`libc`, `libm` and the ELF loader, and no Phantom shared object appears in
`ldd`, so the binary cannot be pulling a framework runtime in at start-up.

Rendering belongs to the terminal. Phantom's `term/render.zig` turns grid cells
into background rectangles and glyph quads for a GPU client. That code is
compiled for Janus, not for Nebula. The tests in this repository run headless,
without a display server, a compositor or a GPU.

## Dependency boundary

Phantom is a build-time Zig package pinned in `build.zig.zon` at commit
`cfc3684` (Phantom 0.2.0):

```zig
.phantom = .{
    .url = "git+https://github.com/Sifr-Dev/Phantom#cfc3684d99c967220ff4cf9d0cdb9874833bc878",
    .hash = "phantom-0.2.0-MNCQvL0SEQC4TRxD0xep3cPDqch8lXQxxq7cygW6dH9G",
},
```

`build.zig` consumes it through the package graph and imports
`phantom-term`. The module is compiled into `nebula`. There is no Phantom
installation, shared library, daemon or configuration file at runtime.

The `git+https` form is deliberate. A Zig `git+` dependency keeps
`build.zig.zon` at the package root. A GitHub `archive/<sha>.tar.gz` download
wraps everything in `Phantom-<sha>/`, which Zig treats as a package without a
manifest.
