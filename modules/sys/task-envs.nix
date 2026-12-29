{ ... }:

{
  # A task environment is a binding from a slot of the shell's grid to a working
  # tree, kept in $XDG_STATE_HOME/hcabel-shell so that the grid survives a
  # reload of the bar — see modules/user/quickshell/qs/core/TaskEnv.qml. What it
  # must not survive is the machine going off: nothing is open in those
  # environments any more, so they come back as beads for tasks that ended and
  # as numbers freeEnv() still counts as taken.
  #
  # Keyed to the boot rather than to the session or to the shell, because
  # neither of those happens once per power cycle — this machine restarts its
  # graphical session several times inside one boot, and clearing the registry
  # there takes a live task away from the user: the windows are gone with the
  # session, so the binding is all that is left to find the way back into the
  # work. The "!" is what buys that distinction. These lines run only in
  # systemd-tmpfiles' --boot pass, so the plain --create --remove pass that a
  # nixos-rebuild switch triggers skips them and a rebuild mid-task leaves the
  # registry alone.
  #
  # agent.json goes with it: an attention flag is about an agent that died with
  # the session, and a stale "blocked" would be inherited by whichever task the
  # environment number is handed to next. claude-usage.json in that same
  # directory is deliberately left — its rate-limit windows are the one piece of
  # state there that genuinely outlives a reboot.
  systemd.tmpfiles.rules = [
    "r! /home/hcabel/.local/state/hcabel-shell/envs.json"
    "r! /home/hcabel/.local/state/hcabel-shell/agent.json"
  ];
}
