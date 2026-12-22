{ pkgs, ... }:

let
  # What turns a Claude Code lifecycle event into one attention level on one
  # task environment. Claude Code runs a hook as a command with the event as
  # JSON on stdin, so this is where the two sides meet: the event names and
  # notification types come from code.claude.com/docs/en/hooks, the environment
  # from the compositor, and the result goes to the shell over IPC.
  #
  # Nothing here may print to stdout. A UserPromptSubmit hook's output is added
  # to the agent's context, so an echo left in while debugging would end up in
  # every prompt the user sends; everything this has to say goes to the log.
  claude-attention = pkgs.writeShellApplication {
    name = "claude-attention";
    runtimeInputs = with pkgs; [
      coreutils
      hyprland # hyprctl; same store path the NixOS module already installs
      jq
      quickshell # qs
    ];
    text = ''
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/hcabel-shell"

      # Claude Code does not surface a failing notification hook anywhere the
      # user would see it, so a resolver that breaks reads as attention having
      # quietly stopped working. Every exit is therefore a zero — an event this
      # cannot place is not the agent's problem — and the reason is left here
      # instead, as the one place to look when nothing is being flagged.
      discard() {
        mkdir -p "$state_dir" 2>/dev/null || true
        printf '%s\t%s\n' "$(date -Is)" "$*" >> "$state_dir/attention.log" 2>/dev/null || true
        exit 0
      }

      event=$(cat) || discard "no event on stdin"

      hook=$(jq -r '.hook_event_name // empty' <<<"$event" 2>/dev/null) || discard "unparsable event"
      kind=$(jq -r '.notification_type // empty' <<<"$event" 2>/dev/null) || discard "unparsable event"

      # An event the shell has no level for is not an error: Claude Code has
      # thirty-odd hooks and a dozen notification types, and only the ones
      # settings.json subscribes to arrive here at all.
      case "$hook" in
        Notification)
          case "$kind" in
            permission_prompt | agent_needs_input | elicitation_dialog | elicitation_url_dialog)
              level=blocked
              ;;
            agent_completed) level=finished ;;

            # The event behind "it pings me again when I don't answer": it fires
            # because the agent is waiting, which the Stop before it already
            # established. Escalating on it would turn every finished turn into
            # "needs a decision" a minute later, and the one distinction this
            # whole capability exists to draw would collapse.
            idle_prompt) exit 0 ;;

            *) exit 0 ;;
          esac
          ;;
        Stop | SubagentStop) level=finished ;;
        StopFailure) level=blocked ;;
        UserPromptSubmit | SessionStart) level=working ;;

        # Interrupt is mapped but not subscribed to: Claude Code 2.1.223 rejects
        # it as an unknown hook event, so settings.json cannot ask for it and it
        # never arrives. Kept for when it does.
        Interrupt | SessionEnd) level=none ;;
        *) exit 0 ;;
      esac

      clients=$(hyprctl clients -j 2>/dev/null) || discard "$hook: hyprctl is not answering"

      # Which window the agent is running in is asked of the compositor at event
      # time rather than stamped into the terminal's environment when it was
      # spawned, because a window moved to another environment has to take its
      # agent's attention with it. modules/user/hypr/terminal.nix walks the same
      # ancestry in the other direction and says why /proc beats terminal IPC.
      pids=()
      pid=$$
      while [ "$pid" -gt 1 ]; do
        pids+=("$pid")

        stat=$(cat "/proc/$pid/stat" 2>/dev/null) || break
        # comm may contain spaces and parens, so cut past the last ")": what is
        # left starts at state, which puts ppid second.
        read -ra fields <<< "''${stat##*') '}"
        pid="''${fields[1]:-0}"
      done

      # The nearest ancestor that owns a window wins, so a hook running under a
      # nested shell still resolves to the terminal it is displayed in.
      ws=$(jq -r --argjson pids "$(printf '%s\n' "''${pids[@]}" | jq -cs .)" \
        'first($pids[] as $p | .[] | select(.pid == $p) | .workspace.id) // empty' \
        <<<"$clients" 2>/dev/null) || discard "$hook: could not read the client list"

      # An agent with no window belongs to no environment — a headless `claude
      # -p` run, or a session whose terminal has already gone. Nothing to flag.
      [ -n "$ws" ] || discard "$hook: no window in any environment"

      # id = env * 10 + slot, the encoding core/TaskEnv.qml owns. A special
      # workspace carries a negative id and a stride multiple is the gap above
      # each decade; neither is a position in the grid.
      if [ "$ws" -lt 1 ] || [ $(( ws % 10 )) -eq 0 ]; then
        discard "$hook: workspace $ws is outside the task grid"
      fi

      env=$(( ws / 10 ))

      # The shell is the only place agent state is reported, so a call that does
      # not land loses the event outright. Nothing can be done about that from
      # here — the shell is reloading, and the next event re-establishes the
      # level — but it is the one failure worth being able to read back.
      if ! answer=$(qs -c hcabel ipc call agent set "$env" "$level" 2>&1); then
        discard "$hook: agent set $env $level: ''${answer:-qs could not be run}"
      fi

      # Checked as well as the status, because qs exits zero even when the call
      # did not land: a missing target prints "Target not found." and succeeds.
      # `set` answers nothing, so anything printed is that report.
      [ -z "$answer" ] || discard "$hook: agent set $env $level: $answer"
    '';
  };
in
{
  home.packages = [ claude-attention ];
}
