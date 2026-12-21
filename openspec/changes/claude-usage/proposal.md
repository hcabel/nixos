# Proposal

## Why

The subscription's two rate-limit windows — the rolling five-hour one and the
weekly one — are what actually stop work, and nothing on this desktop shows
either. The only way to find out is to open a session and run `/usage`, which is
precisely the wrong moment: by then the answer matters because something has
already been refused, and with several agents running at once the budget is
being spent by windows the user is not looking at.

The bar already carries CPU, RAM and battery as ambient facts, read at a glance
and never asked for. Remaining quota belongs in that row, for the same reason:
it is a number the user needs to have seen, not one they would think to go and
look up.

## What Changes

- Capture the two rate-limit windows Claude Code reports — percentage consumed
  and when each resets — and keep the freshest reading in a file the desktop
  shell can read.
- Add a bar chip showing both windows as labelled meters with their
  percentages, in the style of the existing CPU/RAM pair.
- Hide the chip entirely when there is no usable reading, rather than showing a
  zero that cannot be told apart from genuinely unused quota.
- Report usage that is correct with no agent running: a reading never goes
  stale downward inside a window, and a window that has reached its reset time
  reads as empty again without anything having to write to it.
- Give Claude Code a status line, since the status-line command is the only
  channel that carries rate-limit data. It prints the same two percentages in
  the terminal.

## Capabilities

### New Capabilities

- `agent-usage`: how much of the coding agent's subscription quota has been
  consumed, how that reading is kept current without an agent running, and how
  it is surfaced in the desktop bar.

### Modified Capabilities

None. Neither `task-environments` nor `global-overlays` says anything about the
bar's content, and nothing here changes what either of them requires. Usage is
account-wide rather than per environment, so this adds no requirement to the
task grid.

## Impact

- **Agent configuration** — `modules/user/ai/`: a new package providing the
  status-line command, and a `statusLine` key in
  `modules/user/ai/claude/settings.json`. That file is linked out of store and
  is also rewritten by Claude Code at runtime, so the key has to be expressed
  in terms that survive a rebuild without producing a diff — the same
  constraint the `agent-attention` change records for its `hooks` key. The two
  changes touch different keys of the same file and do not conflict.
- **Shell** — `modules/user/quickshell/qs/`: a new singleton owning the reading,
  a new bar chip, and a slot for it in `shell.qml`'s `barLeft`.
- **State** — one more file under `$XDG_STATE_HOME/hcabel-shell/`, the
  directory the environment registry already uses.
- No system-level (`modules/sys/`) changes, and no new dependency beyond `jq`,
  which is already on this machine.
- **Only applies to a claude.ai subscription.** Claude Code reports rate limits
  for Pro, Max and Ultra; on an API key there is nothing to report and the chip
  stays hidden. That is a property of the data source, not a limitation to work
  around.
