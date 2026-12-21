{ pkgs, ... }:

let
  # Claude Code's status-line command is the only channel that carries the
  # subscription's rate-limit windows: it gets the session's state as JSON on
  # stdin, and that object holds `rate_limits.five_hour` and
  # `rate_limits.seven_day`, each with a `used_percentage` and the `resets_at`
  # its window ends at. Hooks do not carry them, which is why this is a status
  # line rather than another entry beside the hooks in settings.json.
  #
  # So this command is both the status line and the desktop bar's sensor. It
  # reads one payload, folds it into
  # $XDG_STATE_HOME/hcabel-shell/claude-usage.json, and prints what that file
  # ends up saying:
  #
  #   { "five_hour": { "used_percentage": 42, "resets_at": 1766332800 },
  #     "seven_day": { "used_percentage": 18, "resets_at": 1766851200 } }
  #
  # Printing the merged figures rather than the ones just received is what keeps
  # the bar and the terminal from disagreeing — they are then two views of one
  # file. A window may be independently absent from either, and an account with
  # no rate limits at all (an API key rather than a subscription) sends none, in
  # which case this prints nothing and writes nothing.
  #
  # The fold, not the last write, is the interesting part. Every session reports
  # the same account-wide numbers, so last-writer-wins is nearly right — but a
  # session idle for an hour still re-runs its status line when the permission
  # mode changes, and would push its hour-old, lower figure over a fresh one.
  # Inside one window usage only climbs, so a reading wins when its `resets_at`
  # is further out, or matches and its percentage is higher. That makes a stale
  # reporter harmless while still letting the figure fall at the one moment it
  # should: when the window itself has turned over.
  #
  # A window whose `resets_at` has passed is dropped rather than kept, because
  # Claude Code stops sending a window once it resets and a kept entry would
  # print a figure the bar — which ages windows out against its own clock — has
  # already stopped showing. The bar still needs that clock of its own: nothing
  # runs this between sessions.
  claude-usage = pkgs.writeShellApplication {
    name = "claude-usage";
    runtimeInputs = with pkgs; [
      coreutils
      jq
      util-linux
    ];
    text = ''
      state_dir="''${XDG_STATE_HOME:-$HOME/.local/state}/hcabel-shell"
      state="$state_dir/claude-usage.json"

      # Locked on a sibling rather than on the state file itself: the write
      # commits by renaming over that path, so two writers locking it by name
      # can end up holding locks on two different inodes. This one is only ever
      # opened.
      lockfile="$state_dir/claude-usage.lock"

      payload=$(cat)

      # Keep only the two windows, and only when both of their numbers are
      # there. An absent window has to stay absent rather than become zero:
      # zero is a claim that nothing has been spent, which is a different fact.
      incoming=$(jq -c '
        def win($o):
          if ($o | type) == "object"
            and ($o.used_percentage | type) == "number"
            and ($o.resets_at | type) == "number"
          then { used_percentage: $o.used_percentage, resets_at: $o.resets_at }
          else null
          end;

        (.rate_limits // {}) as $r
        | [ "five_hour", "seven_day" ]
        | map({ key: ., value: win($r[.]) })
        | map(select(.value != null))
        | from_entries
      ' <<<"$payload" 2>/dev/null) || incoming=""

      # Nothing to report: no rate limits in the payload, or no payload at all.
      # Reporting nothing is the honest answer, and leaving the file alone means
      # a session on an API key cannot blank out what a subscription wrote.
      if [ -z "$incoming" ] || [ "$incoming" = "{}" ]; then
        exit 0
      fi

      mkdir -p "$state_dir"

      exec 9>"$lockfile"
      flock 9

      stored="{}"
      if [ -r "$state" ]; then
        stored=$(jq -c '.' "$state" 2>/dev/null) || stored="{}"
      fi

      merged=$(jq -nc \
        --argjson stored "$stored" \
        --argjson incoming "$incoming" \
        --argjson now "$(date +%s)" '
        def win($o):
          if ($o | type) == "object"
            and ($o.used_percentage | type) == "number"
            and ($o.resets_at | type) == "number"
          then { used_percentage: $o.used_percentage, resets_at: $o.resets_at }
          else null
          end;

        def pick($a; $b):
          if $b == null then $a
          elif $a == null then $b
          elif $b.resets_at > $a.resets_at then $b
          elif $b.resets_at == $a.resets_at
            and $b.used_percentage > $a.used_percentage then $b
          else $a
          end;

        [ "five_hour", "seven_day" ]
        | map({ key: ., value: pick(win($stored[.]); win($incoming[.])) })
        | map(select(.value != null and .value.resets_at > $now))
        | from_entries
      ')

      tmp=$(mktemp "$state.XXXXXX")
      printf '%s\n' "$merged" >"$tmp"
      mv -f "$tmp" "$state"

      line=$(jq -r '
        [ (.five_hour | select(. != null) | "5h \(.used_percentage | round)%"),
          (.seven_day | select(. != null) | "7d \(.used_percentage | round)%")
        ] | join(" · ")
      ' <<<"$merged")

      if [ -n "$line" ]; then
        printf '%s\n' "$line"
      fi
    '';
  };
in
{
  home.packages = [ claude-usage ];
}
