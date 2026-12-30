{ lib, ... }:

let
  inherit (import ./lib.nix lib)
    bind
    bindOpts
    gesture
    ;

  mod = "SUPER";

  # Relative to whichever task environment is in front, rather than naming a
  # workspace outright — so the same key reaches the same role in every task.
  # Quickshell resolves the pair to a workspace id, which is why these go
  # through IPC instead of dispatching directly; see core/TaskEnv.qml. Nothing
  # is bound to 0 as a slot: slot 0 does not exist, so the key is free for the
  # picker below.
  slotBinds = builtins.concatLists (
    builtins.genList (
      i:
      let
        slot = toString (i + 1);
      in
      [
        (bind "${mod} + ${slot}" ''hl.dsp.exec_cmd("${qscall} env focusSlot ${slot}")'')
        (bind "${mod} + CTRL + ${slot}" ''hl.dsp.exec_cmd("${qscall} env moveToSlot ${slot}")'')
      ]
    ) 9
  );

  qscall = "qs -c hcabel ipc call";
in
{
  # Gestures live here rather than beside the other settings because they are
  # binds in everything but name: the vertical pair below is the touchpad twin
  # of the environment arrows further down.
  #
  # Up for the environment *below*, which only reads backwards written out:
  # every other gesture here moves the view with the fingers, so dragging up
  # has to pull the row below into place or the two axes disagree.
  wayland.windowManager.hyprland.settings.gesture = [
    {
      fingers = 3;
      direction = "horizontal";
      action = "workspace";
    }

    (gesture 3 "up" ''hl.exec_cmd("${qscall} env focusEnv next")'')
    (gesture 3 "down" ''hl.exec_cmd("${qscall} env focusEnv prev")'')
  ];

  wayland.windowManager.hyprland.settings.bind = [
    # ── launching ──────────────────────────────────────────────────────────
    # Routed through quickshell so the terminal starts in the current task's
    # worktree; in environment 0 it passes no directory and hypr-terminal falls
    # back to inheriting the focused terminal's, as it always has.
    (bind "${mod} + Return" ''hl.dsp.exec_cmd("${qscall} env terminal")'')
    (bind "${mod} + Space" ''hl.dsp.exec_cmd("${qscall} tabs toggle AppLauncher")'')
    (bind "${mod} + Escape" ''hl.dsp.exec_cmd("${qscall} tabs toggle Power")'')
    # On the left, where the environment beads it explains are: the three panels
    # below are status drawers that belong beside the status modules, and this
    # one reads as the long form of what the left of the bar is already showing.
    (bind "${mod} + A" ''hl.dsp.exec_cmd("${qscall} panels toggle left agent")'')
    (bind "${mod} + N" ''hl.dsp.exec_cmd("${qscall} panels toggle right notifications")'')
    (bind "${mod} + B" ''hl.dsp.exec_cmd("${qscall} panels toggle right bluetooth")'')
    (bind "${mod} + P" ''hl.dsp.exec_cmd("${qscall} panels toggle right powermode")'')

    # ── media keys ─────────────────────────────────────────────────────────
    # The dispatch only applies the change; quickshell watches the values and
    # raises its own readout, so a change made anywhere else surfaces too.
    (bindOpts "XF86AudioRaiseVolume" ''hl.dsp.exec_cmd("${qscall} osd volume up")'' {
      repeat = true;
      locked = true;
    })
    (bindOpts "XF86AudioLowerVolume" ''hl.dsp.exec_cmd("${qscall} osd volume down")'' {
      repeat = true;
      locked = true;
    })
    (bindOpts "XF86AudioMute" ''hl.dsp.exec_cmd("${qscall} osd volume mute")'' {
      locked = true;
    })
    (bindOpts "XF86MonBrightnessUp" ''hl.dsp.exec_cmd("${qscall} osd brightness up")'' {
      repeat = true;
      locked = true;
    })
    (bindOpts "XF86MonBrightnessDown" ''hl.dsp.exec_cmd("${qscall} osd brightness down")'' {
      repeat = true;
      locked = true;
    })

    # ── dictation ──────────────────────────────────────────────────────────
    # Hold V to dictate a sentence, SHIFT + V to toggle and talk a long prompt
    # through without holding a key down. The release bind is the whole of what
    # makes the first one push-to-talk; start and stop reach the daemon as
    # SIGUSR1/SIGUSR2, so the pair cannot desync into a recording left running.
    (bind "${mod} + V" ''hl.dsp.exec_cmd("voxtype record start")'')
    (bindOpts "${mod} + V" ''hl.dsp.exec_cmd("voxtype record stop")'' { release = true; })
    (bind "${mod} + SHIFT + V" ''hl.dsp.exec_cmd("voxtype record toggle")'')

    # ── window management ──────────────────────────────────────────────────
    (bind "${mod} + W" "hl.dsp.window.close()")
    (bind "${mod} + F" ''hl.dsp.window.float({ action = "toggle" })'')
    (bind "F11" ''hl.dsp.window.fullscreen({ mode = "fullscreen", action = "toggle" })'')
    (bind "${mod} + E" ''hl.dsp.layout("togglesplit")'')

    # focus
    (bind "${mod} + left" ''hl.dsp.focus({ direction = "left" })'')
    (bind "${mod} + right" ''hl.dsp.focus({ direction = "right" })'')
    (bind "${mod} + up" ''hl.dsp.focus({ direction = "up" })'')
    (bind "${mod} + down" ''hl.dsp.focus({ direction = "down" })'')

    # swap
    (bind "${mod} + ALT + left" ''hl.dsp.window.swap({ direction = "left" })'')
    (bind "${mod} + ALT + right" ''hl.dsp.window.swap({ direction = "right" })'')
    (bind "${mod} + ALT + up" ''hl.dsp.window.swap({ direction = "up" })'')
    (bind "${mod} + ALT + down" ''hl.dsp.window.swap({ direction = "down" })'')

    # ── task environments ──────────────────────────────────────────────────
    # Vertical because an environment is a row of the grid and a slot is a
    # column; CTRL moves the view, SHIFT carries the window along. Left/right
    # on these modifiers already belong to groups.
    (bind "${mod} + CTRL + up" ''hl.dsp.exec_cmd("${qscall} env focusEnv prev")'')
    (bind "${mod} + CTRL + down" ''hl.dsp.exec_cmd("${qscall} env focusEnv next")'')

    # Closes the environment's windows and drops its directory binding; the
    # worktree itself is only ever removed from the picker. CTRL because it is
    # already the environment axis on the arrows above, and not SHIFT + W, which
    # would sit one slip from SUPER + W and close nine windows instead of one.
    (bind "${mod} + CTRL + W" ''hl.dsp.exec_cmd("${qscall} env remove")'')
    (bind "${mod} + CTRL + T" ''hl.dsp.exec_cmd("${qscall} panels toggle left EnvPicker")'')

    # ── globals ────────────────────────────────────────────────────────────
    # The browser and chat live on special workspaces rather than in a slot, so
    # they overlay whichever task is in front and stay one key from all of them.
    # Hyprland keeps reporting the workspace underneath as active, so raising
    # one does not read as leaving the environment. T and C are unshifted
    # home-adjacent keys on this Colemak-DH layout; deliberately not ALT+W,
    # which sits one slip from SUPER+W and closes the window.
    #
    # The name is positional. A table argument is accepted and reported as "ok"
    # but silently toggles the unnamed default special workspace, so it reads as
    # working while opening an empty overlay.
    (bind "${mod} + T" ''hl.dsp.workspace.toggle_special("web")'')
    (bind "${mod} + C" ''hl.dsp.workspace.toggle_special("chat")'')

    # ── groups ─────────────────────────────────────────────────────────────
    (bind "${mod} + G" "hl.dsp.group.toggle()")
    (bind "${mod} + ALT + G" "hl.dsp.window.move({ out_of_group = true })")
    (bind "${mod} + CTRL + left" "hl.dsp.group.prev()")
    (bind "${mod} + CTRL + right" "hl.dsp.group.next()")

    # Move the focused window into the group next to it, in that direction.
    (bind "${mod} + SHIFT + left" ''hl.dsp.window.move({ into_or_create_group = "left" })'')
    (bind "${mod} + SHIFT + right" ''hl.dsp.window.move({ into_or_create_group = "right" })'')

    # ── mouse ──────────────────────────────────────────────────────────────
    (bindOpts "${mod} + mouse:272" "hl.dsp.window.drag()" { mouse = true; })
    (bindOpts "${mod} + mouse:273" "hl.dsp.window.resize()" { mouse = true; })
    (bind "${mod} + S" ''hl.dsp.exec_cmd("hypr-kbptr detect")'')
    (bind "${mod} + SHIFT + S" ''hl.dsp.exec_cmd("hypr-kbptr grid")'')
  ]
  ++ slotBinds;
}
