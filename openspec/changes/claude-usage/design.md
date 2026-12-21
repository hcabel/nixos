# Design

## Context

See `proposal.md` — Why. The constraints that shape the approach:

- **The status line is the only channel that carries rate limits.** Claude Code
  runs the `statusLine` command with a JSON object on stdin, documented at
  `code.claude.com/docs/en/statusline`, and that object carries
  `rate_limits.five_hour` and `rate_limits.seven_day`, each with a
  `used_percentage` from 0 to 100 and a `resets_at` in unix epoch seconds.
  Hooks do not carry these fields, so the event channel the `agent-attention`
  change builds cannot be reused.
- **The channel only exists while a session is open.** The object appears only
  after a session's first API response, each window may be independently
  absent, and Claude Code drops a window once its `resets_at` has passed. The
  command re-runs on session start or resume, each new assistant message,
  `/compact`, a permission-mode change, a vim-mode toggle, a change to the
  `command` itself, and when a window's `resets_at` elapses — debounced at
  300ms. Nothing runs between sessions.
- **Several sessions run at once.** Every task environment can hold an agent,
  and each reports the same account-wide numbers independently.
- **`~/.claude/settings.json` is an out-of-store symlink** into
  `modules/user/ai/claude/settings.json` (see `modules/user/ai/default.nix`),
  committed to the repo *and* rewritten by Claude Code at runtime. The
  `agent-attention` design records the consequence for its `hooks` key; the same
  applies to `statusLine`.
- **The shell reloads constantly** — `qs/` is symlinked for hot reload, so
  in-memory-only state is lost several times an hour while developing.
- **`$XDG_STATE_HOME/hcabel-shell/` already exists**, realised by the `.keep` in
  `modules/user/quickshell/default.nix` because `FileView` will not create a
  parent directory and the first write would otherwise fail silently.

## Goals / Non-Goals

**Goals:**

- A figure that is correct with nothing running, which means the shell has to be
  able to age a reading out on its own rather than waiting to be told.
- Tolerance of many independent reporters, including stale ones.
- A readout that is absent rather than wrong when the data source is.

**Non-Goals:**

- Showing time to reset. The reset time is needed to age a reading out, but the
  user asked for how much is left, not when it comes back; putting a countdown
  in the chip widens it for a fact that is one `/usage` away.
- History or a usage graph. The bar reports the present; a trend belongs to a
  panel, and no panel was asked for.
- Cost in dollars, or per-model breakdowns. Neither is in the data the status
  line carries.
- Working on an API key. `rate_limits` is a subscription fact and its absence is
  a designed state, not a gap to fill from somewhere else.

## Decisions

### The status-line command doubles as the sensor

One `claude-usage` command, a `writeShellApplication` in `home.packages`,
reads the status-line JSON on stdin, merges the two windows into
`$XDG_STATE_HOME/hcabel-shell/claude-usage.json`, prints `5h 42% · 7d 18%`, and
exits 0.

Printing as well as writing is close to free and avoids a worse outcome: a
script that prints nothing leaves the status-line row blank, so configuring a
status line at all spends that row either way. Printing the same two figures is
what keeps the bar and the terminal from disagreeing.

*Alternative considered.* Querying the usage endpoint the `/usage` command uses,
on a timer, independent of any session. It would be fresh with nothing running
and need no status line at all — but it means the shell holding its own copy of
an OAuth token, refreshing it, and depending on an endpoint that is not a
documented interface. The status line is documented, needs no credentials, and
its staleness is solvable; this is not.

*Alternative considered.* Deriving usage from the token counts in
`~/.claude/projects/*/*.jsonl`. Those give tokens spent, not the fraction of a
subscription limit consumed — the limit itself is never written down locally, so
the percentage cannot be recovered from them.

### Declared by bare command name, not store path

`settings.json` refers to the command as a bare `claude-usage`. `home.packages`
puts it on the session PATH, and the `command` field runs in a shell, so the
bare name resolves.

A store path would churn: `settings.json` is committed *and* rewritten by Claude
Code at runtime, so a path that changes on every rebuild of the package produces
a rebuild diff in a file the agent is also editing. This is the same reasoning
the `agent-attention` design gives for `claude-attention`, and the two keys sit
side by side in the same file without overlapping.

### `resets_at` keys a monotonic merge, taken under a lock

Each window is stored as its `used_percentage` and its `resets_at`. A reading
replaces the stored one when its `resets_at` is greater, or when `resets_at`
matches and `used_percentage` is higher. Otherwise the stored one stands. The
read-modify-write is taken under `flock` and committed by renaming a temp file
over the state file.

The lock is held on a sibling `claude-usage.lock` rather than on the state file
itself, precisely because of that rename: two writers locking the state file *by
name* can end up holding locks on two different inodes, one of them already
replaced. The lock file is only ever opened, never renamed over.

A window whose `resets_at` has passed is dropped from the merged result rather
than carried. Claude Code stops sending a window once it resets, so a kept entry
would be a figure the bar — which ages windows out against its own clock — has
already stopped showing, and the terminal would then contradict it.

Last-writer-wins is almost right, because every session reports the same
account-wide numbers — but not quite. A session idle for an hour still re-runs
its status line when the permission mode changes, and would push its hour-old,
*lower* figure over a fresh one. Inside one window usage only climbs, so keying
on `resets_at` and taking the maximum is exactly the rule that makes a stale
reporter harmless, while still letting the figure fall at the one moment it
legitimately should: when the window itself changes.

*Alternative considered.* Stamping each write with its own timestamp and keeping
the newest. It does not help — an idle session's stale figure is written *now*,
so by wall clock it is the newest thing there is. What distinguishes the two
readings is not when they were written but which is further along, and
`used_percentage` already says that.

*Alternative considered.* No lock, accepting that two simultaneous writers can
interleave. With one agent per environment and a 300ms debounce the race is
narrow, but the failure mode is a truncated file, which the shell then reads as
no data at all and responds to by hiding the chip — a visible glitch for the
sake of two lines.

### Expiry is recomputed from the shell's clock, not written

The singleton re-evaluates both windows against the current time on a timer, and
a window whose `resets_at` has passed reads as empty.

This is what makes the readout correct with nothing running, which is most of
the time. Nobody writes between sessions, so a reading that could only be
corrected by a writer would show yesterday's 90% indefinitely. The reset time is
in the data precisely so the shell can do this itself, and it is also why
`resets_at` is stored rather than used and discarded.

### No `refreshInterval`

The `statusLine` setting can re-run the command on a timer. It is deliberately
left unset: a timer would make every idle session report its stale figure
periodically, which is the exact case the merge rule exists to absorb. Event
triggers alone mean a session reports when something actually happened in it.

### State in a file, state owned by a singleton

`qs/core/ClaudeUsage.qml` owns the reading, read through a `FileView` with
`watchChanges` so a write lands in the bar without polling, `printErrors: false`
because the file is absent until something first writes it, and a non-blocking
load — nothing allocates off this reading, unlike the environment registry,
which blocks because handing out an already-taken environment would be worse
than a slow start. It exposes each window as a value in 0..1 for `Meter`,
alongside the reset time and whether the window is usable at all.

Being non-blocking costs two things that `TaskEnv` does not pay. The contents
have to be taken from the load signal rather than bound to `store.text()`, since
that is a method and not a property: a binding on it evaluates once against the
empty file and never again. And the `FileView` needs `preload: true`, because it
only starts reading when something calls `text()`, blocks on the first load, or
is preloaded — reading in `onLoaded` is none of those, so without it `loaded`
never fires at all. Neither failure logs anything; both show up only as a chip
that never appears.

This follows `qs/core/TaskEnv.qml`'s file-backed state and the
`SystemStats`/`Performance` split: a singleton owns the numbers so a panel could
later show the same ones without a second reader.

### The chip is named for what it shows

`qs/modules/Credit.qml`, a `BarChip` holding two gauges built the way
`Performance.qml` builds its CPU/RAM pair — label, `Meter`, monospaced
percentage — with the tone ramping from `Style.accent` towards `Style.danger` as
a window approaches exhaustion, animated with the same `ColorAnimation`
`Battery` uses for its own low state.

It has to be named differently from the singleton because `shell.qml` imports
both `qs.core` and `qs.modules`, the same split that gives `PowerMode` and
`PowerModeButton` their names. `Credit` puts it in the bar's family of
`Battery`, `Clock`, `Volume` — named for the fact it reports rather than for
where the fact comes from.

### Hidden rather than zero

`visible` follows whether either window has a usable reading, the way `Battery`
hides itself on a machine with no battery. An empty meter is a claim that
nothing has been spent; no chip is a claim about nothing. The second is the true
one before the first reading of a boot, and on an API key it is true
permanently.

## Risks / Trade-offs

- **The status line's shape is a documented but moving interface.** → Absence is
  already a designed state, so a renamed field degrades to a hidden chip rather
  than a wrong number. The failure is silent, which is why the end-to-end check
  — open a session, confirm the state file gains both windows — is a task rather
  than an assumption.
- **A blank status-line row costs the built-in footer hints.** Configuring a
  status line makes Claude Code drop `? for shortcuts` and the voice-dictation
  hint. → Accepted knowingly; the row prints the two figures, so it is not
  spent on nothing.
- **A slow status-line script delays the terminal's own readout**, and an
  in-flight one is cancelled when the next trigger arrives. → The command is a
  few `jq` calls and one locked write, with no network and no `git`; nothing in
  it can block for long. Being cancelled mid-write is also why the commit is a
  rename rather than an in-place edit.
- **The five-hour window may slide rather than reset.** The docs call it
  rolling, which would mean `resets_at` moving continuously and
  `used_percentage` able to fall inside what looks like one window. → The merge
  rule degrades correctly: a moving `resets_at` is always greater, so the rule
  becomes last-writer-wins, which is the right answer for a sliding window.
- **The figure can be behind reality by one session's idleness.** If the only
  agent that has run recently reported at 40% and then kept working without its
  status line re-running, the bar lags. → Bounded by the trigger list: a new
  assistant message re-runs it, so the lag is at most one turn of one agent.
- **`settings.json` is written by two parties.** → Only the `statusLine` key is
  managed here, declared without a store path so a rebuild produces no diff
  against what the agent writes.

## Migration Plan

Nothing to migrate: the state file is created on first write and has no prior
form. Rollback is removing the `statusLine` key and the chip — the state file is
then inert and can be deleted or left.

The one ordering constraint is that adding the chip to `Frame`'s `barLeft`
changes `shell.qml`'s own structure, which does not hot-reload; the chip simply
never draws until `systemctl --user restart quickshell`.

It goes after `EnvStrip` rather than before it, so the environment beads keep
the bar's left edge. The cost is that `EnvStrip`'s width animates on every
environment switch — the current bead grows into a named pill — so the meters
shift by a few pixels each time. Pinning the chip to the edge instead would
have held it still, at the price of moving the beads whenever the chip appears
or hides.

## Open Questions

- Whether `five_hour.resets_at` is fixed for the life of a window or moves with
  a sliding one. Safely deferred: the merge rule is correct either way, and
  neither the specs nor the task breakdown depends on the answer. Observing the
  real values during the end-to-end check settles it.
