# Tasks

Independent of the `agent-attention` change — the two touch different keys of
`modules/user/ai/claude/settings.json` and share no code. Either order is fine.

Per `CLAUDE.md`, run `nix flake check` and
`nixos-rebuild dry-build --flake .#msi-laptop` after every `.nix` edit, never
build a VM, and never `nixos-rebuild switch` without the user's explicit
go-ahead.

Two traps from `qs/README.md` apply throughout. Every new `.qml` file needs a
line in its directory's `qmldir` **and** a `git add` before the flake can see
it — `dry-build` never runs the builder, so the greeter's file check passes and
the failure only surfaces at `switch`; build the toplevel instead
(`nix build .#nixosConfigurations.msi-laptop.config.system.build.toplevel`).
And adding the chip to `Frame`'s `barLeft` changes `shell.qml`'s own structure,
which does not hot-reload: until `systemctl --user restart quickshell`, the
chip simply never draws.

A mock status-line payload is the fixture for most of group 1:

```json
{"rate_limits":{"five_hour":{"used_percentage":42,"resets_at":1766332800},
                "seven_day":{"used_percentage":18,"resets_at":1766851200}}}
```

## 1. The sensor

- [x] 1.1 Add `modules/user/ai/usage.nix` defining a `claude-usage`
      `writeShellApplication` with `jq`, `coreutils` and `util-linux` as
      `runtimeInputs`, and import it from `modules/user/ai/default.nix` into
      `home.packages`, following the shape of `modules/user/hypr/task-env.nix`.
      It reads stdin once and exits 0 unconditionally. Verify with
      `nix flake check` and `dry-build`, and by building the package alone
      (`nix build .#homeConfigurations…` or `nix-build` on the derivation) and
      running it with empty stdin: exit 0, no output, no file written.
- [x] 1.2 Extract both windows with `// empty` so an absent window stays absent
      rather than becoming zero, and print `5h 42% · 7d 18%` on stdout, dropping
      a window that is absent and printing nothing at all when `rate_limits`
      is. Verify by piping three payloads — both windows, `seven_day` only, and
      one with no `rate_limits` key — and confirming the three outputs are the
      full line, `7d 18%` alone, and nothing.
- [x] 1.3 Write `$XDG_STATE_HOME/hcabel-shell/claude-usage.json` holding each
      window's `used_percentage` and `resets_at`, taking the read-modify-write
      under `flock` on the state file and committing it by renaming a temp file
      over it. Verify that one invocation leaves valid JSON with both windows
      (`jq .` exits 0), and that twenty invocations launched in parallel leave
      a file that still parses.
- [x] 1.4 Implement the monotonic merge from `design.md` — Decisions: a window's
      stored reading is replaced when the incoming `resets_at` is greater, or
      when `resets_at` matches and `used_percentage` is higher; otherwise it
      stands. Verify by replaying four payloads against a stored 60% and
      confirming each outcome: same `resets_at` with 40% leaves 60%, same with
      72% gives 72%, a greater `resets_at` with 5% gives 5%, and a payload
      omitting that window leaves it untouched.
- [x] 1.5 Document the command's contract in `usage.nix`'s header comment the
      way `task-env.nix` documents `task-env`'s — the JSON it writes, the merge
      rule and why it exists, and why `settings.json` names it without a store
      path. Verify by reading it against `design.md` — Decisions and confirming
      it states the *why* rather than restating the script.

## 2. Giving Claude Code a status line

- [x] 2.1 Add `"statusLine": { "type": "command", "command": "claude-usage" }`
      to `modules/user/ai/claude/settings.json`, as a bare command name and with
      no `refreshInterval`, per `design.md` — Decisions. Verify that
      `jq -e '.statusLine.command == "claude-usage"' settings.json` passes, that
      `rg '/nix/store' settings.json` finds nothing, and that `nix flake check`
      and `dry-build` stay clean.

## 3. Shell state

- [x] 3.1 Add `qs/core/ClaudeUsage.qml` and its `singleton` line in
      `core/qmldir`: a `FileView` on the state file with `watchChanges: true`,
      `printErrors: false` and a non-blocking load, parsing both windows.
      Verify by writing a known state file by hand, reloading the shell, and
      confirming the parsed figures come out — a temporary `console.log` read
      back from `journalctl --user -u quickshell` is enough — and that with the
      file absent the log carries no error.
- [x] 3.2 Expose each window as a value in 0..1 for `Meter`, alongside its reset
      time and whether it is usable, plus one `available` flag covering whether
      either window is. Verify against three hand-written state files: both
      windows present, `seven_day` alone (that window usable, the other not,
      `available` true), and no file at all (`available` false).
- [x] 3.3 Re-evaluate both windows against the current time on a timer so a
      window past its `resets_at` reads as empty with nothing having written,
      per `design.md` — Decisions. Verify with a state file whose `five_hour`
      reset is in the past — that window reads empty while `seven_day` keeps its
      figure — and with one a few seconds ahead, confirming it flips to empty
      within one timer period without any write.

## 4. The chip

- [x] 4.1 Add `qs/modules/Credit.qml` and its line in `modules/qmldir`: a
      `BarChip` with two gauges built on the `component Gauge:` pattern in
      `modules/Performance.qml` — label `5H`/`7D`, a `Meter`, and the
      monospaced percentage. Verify in 4.2, which is the first point at which it
      draws.
- [x] 4.2 Add `Credit {}` to `Frame`'s `barLeft` in `shell.qml`, after
      `EnvStrip`, then `systemctl --user restart quickshell`. Verify the chip
      draws with both meters and both percentages matching the state file, that
      editing the file by hand moves the meters without a reload, and that it
      sits on the same vertical centre as the right-hand chips despite
      `EnvStrip` being the full height of the bar.
- [x] 4.3 Ramp the tone from `Style.accent` towards `Style.danger` as a window
      approaches exhaustion, animated with the `ColorAnimation` `modules/
      Battery.qml` uses for its low state. Verify by writing state files at a
      low and a high percentage and confirming the colour changes between them
      and animates rather than snapping.
- [x] 4.4 Bind `visible` to `available` so the chip is absent rather than empty
      when there is no reading. Verify by moving the state file aside — the chip
      disappears and the neighbouring chips close up — and by restoring it.

## 5. Integration

- [x] 5.1 Update `modules/user/quickshell/qs/README.md`: add `ClaudeUsage` to
      the `core/` singleton list and `Credit` to the `modules/` chip list, and
      note the new state file beside the existing `envs.json` sentence,
      including that it is written by the agent's status line rather than by the
      shell. Verify by reading the changed paragraphs against the directory
      listings they describe.
- [x] 5.2 `git add` both new `.qml` files and build the toplevel
      (`nix build .#nixosConfigurations.msi-laptop.config.system.build.toplevel`)
      rather than trusting `dry-build`, so the greeter's file check actually
      runs. Verify the build succeeds.
- [ ] 5.3 Ask the user to apply the configuration, then verify end to end
      against a real session: open Claude Code, send one prompt so the first API
      response lands, confirm the terminal row shows the two percentages, that
      `$XDG_STATE_HOME/hcabel-shell/claude-usage.json` gains both windows, and
      that the chip's figures match what `/usage` reports. Record the observed
      `five_hour.resets_at` behaviour across two turns, which settles
      `design.md` — Open Questions.
