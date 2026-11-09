# Limits

**English** | [العربية](ar/limits.md)

Nebula does one job: own PTYs and expose them over a local socket. These are the
boundaries of that job as the code stands.

## Platform

- Linux only. The engine calls Linux syscalls directly for sockets, `statx`,
  `flock`, `poll`, `openpty`, `fork` and signal handling. There is no macOS,
  BSD or Windows build.
- x86_64 Linux is the only platform tested here and in CI.
- A Unix socket and a local PTY are required. There is no TCP, TLS, SSH or
  remote transport.

## Sessions

- One engine process is one session. There is no session name, no session
  registry and no state that survives the process.
- When the engine exits, its panes are killed. There is no resume, no
  reattach-after-crash and no scrollback recovery.
- `detach` detaches a client from one pane. It does not detach from a session
  and it does not keep the engine alive.
- One engine owns one socket path. A second engine on the same path is refused
  rather than joined.
- Multiple clients can connect, but the engine has no notion of a controlling
  client, focus or ownership. Any process that can open the socket can drive
  every pane.

## Panes and layout

- Panes form a flat list. There is no split tree, no tab model, no stacking, no
  focus order, no workspace and no geometry beyond columns and rows.
- `split` creates a new pane at the source pane's size and records nothing about
  the relationship. The client decides where the pane appears.
- The engine stores no screen rectangles. A client that wants a tiled, tabbed or
  floating layout implements it outside Nebula.
- Panes that exit on their own remain in `ls` until they are closed. A script
  that spawns many short-lived panes without closing them accumulates entries.
- `close` tears down the pane's PTY, grid, replay buffer and wait state. A
  closed pane id is not reused inside the session.

## Text and rendering

- The engine is text and capture oriented. It does not render panes and has no
  window, GPU context, font atlas or input handling.
- `capture` returns plain text. It strips trailing spaces and drops color,
  bold, underline, cursor position and other attributes.
- The VT layer handles text attributes, alternate screen, scroll regions, kitty
  keyboard flags, bracketed paste and synchronized output. It does not
  implement sixel, Kitty graphics or OSC 8 hyperlinks.
- `attach` streams raw PTY bytes, not frames. The client must parse the VT
  stream and paint it. The replay buffer is capped at 4 MiB of raw output.

## Memory

- Each pane allocates 10,000 scrollback lines when it is created. At 100
  columns and 16 bytes per cell that is roughly 16 MB per pane before the
  alternate screen and the 4 MiB replay buffer.
- Memory therefore grows with pane count and column width, not with the amount
  of output. A session with many wide panes is expensive even when idle.

## Resize

- `resize` changes the PTY size and recreates the grid at the new dimensions.
  The engine's copy of prior cells and all scrollback for that pane are
  discarded, and parser state is reset.
- The program in the pane receives `SIGWINCH` and may repaint. Text that the
  program does not repaint is gone.
- Shrinking a pane cannot preserve lines that no longer fit.

## Run and capture semantics

- `run` writes the command string and a newline to the PTY. It does not start a
  process directly, quote arguments or wait for a shell prompt.
- `run --wait` returns when output has been quiet for 300 ms, when the pane
  process exits, or after 15 seconds. It returns the visible screen, not a
  command result object.
- `exit_code` is `-1` while the pane process is still alive. A successful
  command inside a persistent shell still reports `-1`.
- `capture` reads the visible screen, or the scrollback when `--scrollback` is
  passed. It does not capture the replay stream.

## CLI

- `--socket PATH` must follow the subcommand immediately. Operation flags and
  pane ids come after it. Any other placement is treated as an operand.
- `run` joins all remaining arguments with spaces. The caller is responsible
  for shell quoting.
- Malformed operands return a Zig error trace and exit status 1. Only the
  documented refusal paths use the clean exit codes 2 through 5.
- The CLI has no interactive mode, no key handling and no pane switching. It
  executes one request per invocation.

## Naming and protocol

- The wire identity is `phantom-rex`, the socket basename is
  `phantom-rex.sock`, and the environment override is `PHANTOM_REX_SOCK`.
  These names belong to the shipped version 1 contract even though the product
  is Nebula.
- The protocol reports `version: 1`. There is no generated client library and
  no compatibility policy beyond that field.
- The default socket path assumes uid 1000 when `PHANTOM_REX_SOCK` and
  `XDG_RUNTIME_DIR` are both unset.

## Security

- The socket is chmod `0600`. Filesystem access to that path is the only access
  control. There is no token, peer credential check or per-operation
  authorization.
- Anything that can open the socket can spawn commands as the engine's user,
  read any pane's screen and close any pane.

## Distribution

- Nebula is not published to a package registry. Build it from source with the
  pinned Zig and the pinned Phantom dependency.
- `zig build dist` copies the binary to `zig-out/bin/nebula`. There is no
  installer, service unit, man page or packaged release artifact.
