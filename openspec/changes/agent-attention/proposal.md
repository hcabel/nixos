# Proposal

## Why

With several coding agents running at once, the thing that actually costs time
is not finding a window — it is noticing that one of them stopped and is waiting
on a decision. Today the desktop shell has no idea an agent exists:
`qs/core/Notifications.qml` is a generic freedesktop server, so an agent's ping
arrives as a toast indistinguishable from a chat message and carrying no clue
which task produced it.

Worse, the pings are noise rather than signal. An agent that has finished and is
waiting re-notifies while it stays idle, so the same fact is announced
repeatedly, and a toast still appears for the task already on screen. The result
is a notification stream that gets dismissed reflexively, which is the opposite
of attention.

What is needed is not more notifications but fewer: a per-task indication of
whether an agent needs a decision, has merely finished, or is still working —
visible at a glance, never repeated, and cleared by the act of looking.

## What Changes

- Ingest the structured lifecycle events the agent already emits and resolve
  each one to the task environment whose window produced it.
- Collapse those events into one attention level per environment —
  *needs a decision*, *finished*, *working*, or nothing — so that repeated
  events about the same fact leave the level unchanged instead of announcing it
  again.
- Distinguish an agent that is blocked on the user from one that has simply
  finished, since the first interrupts and the second does not.
- Clear an environment's attention when the user focuses it, on the grounds that
  looking at it is the acknowledgement.
- Encode the level on each environment's indicator in the bar, by form rather
  than colour alone, and add a panel listing every environment with its agent
  detail.
- Stop routing the agent's own notifications to the desktop notification daemon,
  so the same fact is not reported twice.
- **BREAKING**: agent activity no longer appears in the notification centre. It
  appears only on the environment indicators and in the new panel.

## Capabilities

### New Capabilities

- `agent-attention`: how a coding agent's state is attributed to a task
  environment, reduced to a single attention level, surfaced in the desktop
  shell and cleared.

### Modified Capabilities

None. This change depends on `task-environments` for environment identity but
adds no requirement to it — the environment indicator's existence is already
specified there, and what this change adds is a separate requirement about what
that indicator additionally conveys.

## Impact

- **Depends on** the `task-environments` change: resolving an event to an
  environment requires environments to exist. This change is not implementable
  before it.
- **New package** — a small resolver that reads a lifecycle event on stdin,
  attributes it to an environment, and forwards the level to the shell. It goes
  in `modules/user/ai/`, alongside the rest of the agent configuration.
- **Shell** — `modules/user/quickshell/qs/`: a new singleton owns per-environment
  attention, a new left-edge panel lists it, and the bar's environment strip
  gains level-dependent form.
- **Agent configuration** — `modules/user/ai/claude/settings.json` gains the
  lifecycle hooks and switches the notification channel. That file is linked out
  of store and is also written by the agent at runtime, so the hooks must be
  declared in terms that survive a rebuild without producing a diff.
- **Shell prompt** — `modules/user/terminal.nix`: the fish `done` plugin
  announces any command over 15s, which includes every agent session on exit; it
  needs excluding to avoid a second redundant notification.
- No system-level (`modules/sys/`) changes.
