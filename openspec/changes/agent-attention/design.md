# Design

## Context

See `proposal.md` — Why. The constraints that shape the approach:

- **Depends on `task-environments`.** Environment identity, the registry and the
  `env` IPC target all come from that change. This one is not implementable
  before it.
- **Claude Code hooks are the event source.** Hooks run a command with a JSON
  event on stdin. The relevant events and their payload fields are documented at
  `code.claude.com/docs/en/hooks`; the decisive one is `Notification`, which
  carries a `notification_type` field distinguishing a permission request from
  an idle reminder from a completed background agent.
- **`~/.claude/settings.json` is an out-of-store symlink** into
  `modules/user/ai/claude/settings.json` (see `modules/user/ai/default.nix`),
  which is committed to the repo *and* rewritten by Claude Code at runtime to
  persist UI preferences. Anything added to it has to tolerate both.
- **Quickshell already runs a notification server.** `qs/core/Notifications.qml`
  owns the freedesktop socket, so whatever the agent sends through that channel
  lands in the notification centre unless the agent is told not to send it.
- **The shell reloads constantly** — `qs/` is symlinked for hot reload, so
  in-memory-only state is lost several times an hour while developing.

## Goals / Non-Goals

**Goals:**

- One attention level per environment, idempotent under repeated events.
- Attribution that survives moving an agent's window between environments.
- No second notification channel: the shell is the only place agent state is
  reported.

**Non-Goals:**

- Showing *why* an environment needs attention on the indicator itself. The user
  asked for "it needs me", not a reason; the reason is one keypress away in the
  panel, and the agent's own terminal has the detail.
- Tracking agents that have no window — a headless `claude -p` run is out of
  scope, and events from one are discarded.
- Per-session granularity. Two agents in one environment collapse to that
  environment's level; the environment is the unit the user navigates to.

## Decisions

### Map hook events to levels, with `idle_prompt` deliberately inert

```
  hook              notification_type        -> level
  ---------------------------------------------------------
  Notification      permission_prompt        -> BLOCKED
                    agent_needs_input        -> BLOCKED
                    elicitation_dialog       -> BLOCKED
                    elicitation_url_dialog   -> BLOCKED
                    idle_prompt              -> (no change)
                    agent_completed          -> FINISHED
  Stop              --                       -> FINISHED
  SubagentStop      --                       -> FINISHED
  StopFailure       --                       -> BLOCKED
  Interrupt         --                       -> NONE
  UserPromptSubmit  --                       -> WORKING
  SessionStart      --                       -> WORKING
  SessionEnd        --                       -> NONE
```

`idle_prompt` is the event behind "it pings me again when I don't respond
quickly": it fires because the agent is waiting, which the preceding `Stop`
already established. Treating it as a no-op rather than an escalation is what
makes the difference between *finished* and *blocked* mean something — if idle
reminders promoted a finished environment, every completed turn would become
"needs a decision" after sixty seconds and the distinction would collapse.

*Alternative considered.* The `PermissionRequest` hook fires specifically when a
tool call needs a decision and is more precise than `Notification` +
`notification_type`. Using both would double-count the same fact, and
`Notification` is needed anyway for `agent_completed` and the elicitation cases,
so it is the single source.

### Resolve the environment by walking `/proc`, not by an environment variable

The resolver reads its own ancestry in `/proc` until it finds a PID that matches
an entry in `hyprctl clients -j`, then reads that client's workspace and derives
the environment from it.

This is what makes "attribution follows a moved window" true: the answer is
recomputed from the compositor at event time rather than fixed when the terminal
was spawned. `modules/user/hypr/terminal.nix` already performs very nearly this
walk, with a comment explaining why `/proc` beats terminal-specific IPC — the
same reasoning applies, and the resolver should follow that file's shape.

*Alternative considered.* Stamping `TASK_ENV=<n>` into the terminal's
environment at spawn. One line instead of twenty, but it goes stale the moment a
window is moved, which the spec explicitly forbids.

*Note.* `hypr-terminal` launches a fresh terminal process per window, so one
process maps to one window and the walk is unambiguous. A terminal configured as
a single instance serving many windows would break this; that is a reason not to
turn kitty's single-instance mode on.

### Hooks declared by bare command name, not store path

The resolver ships as a `writeShellApplication` in `home.packages`, and
`settings.json` refers to it as a bare `claude-attention`.

A store path would be the obvious choice but is wrong here specifically because
`settings.json` is committed: the path changes on every rebuild of the package,
producing a diff in a file that Claude Code also rewrites at runtime, so every
rebuild would conflict with the agent's own edits. `home.packages` puts the
command on the session PATH that hooks inherit, so the bare name resolves.

### Silence the agent's own channel rather than filter in the shell

Set `preferredNotifChannel` to `bell`, which with the existing
`enable_audio_bell = false` in `modules/user/terminal.nix` produces nothing
audible or visible. Also add `claude` to the fish `done` plugin's
`__done_exclude`, since that plugin announces any command over 15 seconds and
would otherwise fire on every agent session exit.

*Alternative considered.* Letting the agent keep notifying and filtering those
notifications out inside `Notifications.qml` by application name. Rejected: the
agent reaches the notification daemon via the terminal, so the toasts carry the
terminal's identity and filtering them would also suppress genuine notifications
from anything else running in a terminal.

### Attention state in its own singleton, persisted

`qs/core/AgentState.qml` holds `env -> level`, persisted alongside the
environment registry under `$XDG_STATE_HOME/hcabel-shell/`, reached through a
fifth `IpcHandler` target, `agent`.

Separate from `TaskEnv` because the two have different lifetimes and different
owners: `TaskEnv` is structural and derived from the compositor, `AgentState` is
transient and pushed in from outside. Persisting it is what satisfies "attention
survives a shell restart", which matters more here than for the grid — a lost
flag means an agent waits unnoticed, whereas a lost grid is re-derived.

Clearing on focus is implemented by watching the current environment in
`TaskEnv` rather than by having the bar clear it, so the rule holds regardless
of which view happens to be visible.

### Form, not colour, for the level

The indicator distinguishes levels by shape and motion — blocked as a filled
chip with a pulsing ring in `Style.danger`, finished as an accent-outlined chip,
working as a dim chip with a slow sweep, none as a bare bead. All four come from
existing `Style` tokens.

This is what the spec's "by form and not by colour alone" requires, and it is
what the user asked for: a design element rather than a highlight.

## Risks / Trade-offs

- **The `/proc` walk is the fragile part of the design.** → It is confined to
  one script with one job, it already has a close precedent in the repo, and it
  is directly testable by piping a synthetic event into the resolver without any
  agent running.
- **A hook failure is silent.** Claude Code does not surface a failing
  notification hook prominently, so a broken resolver would look like "attention
  stopped working". → The resolver exits zero and logs to
  `$XDG_STATE_HOME/hcabel-shell/attention.log` on failure, so there is somewhere
  to look.
- **Events are lost while the shell reloads**, since the IPC call has no
  receiver. → An agent that finishes during a reload goes unflagged. Accepted
  for now: it is a development-time window, and the next event re-establishes
  the level.
- **Two agents in one environment collapse to one level.** → By design; the
  environment is the navigational unit. If this bites, the panel is where
  per-session detail would be added.
- **`settings.json` is written by two parties.** → Only the `hooks` and
  `preferredNotifChannel` keys are added by hand, and both are keys Claude Code
  does not itself write; a merge conflict would mean the agent started managing
  one of them, which is worth noticing rather than hiding.

## Open Questions

- Whether `Stop` alone is enough to mean *finished*, or whether an agent that
  stops mid-plan and expects a follow-up should read as *blocked*. This only
  changes which level one event maps to, not the structure, so it can be settled
  after living with it.
