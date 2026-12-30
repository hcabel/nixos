{ config, pkgs, ... }:

let
  # Through .live rather than a worktree, matching modules/sys/nix.nix and the
  # two out-of-store symlinks in modules/user/ai and modules/user/quickshell.
  liveFlake = "${config.home.homeDirectory}/nixos/.live";

  # `os` used to be a fish abbreviation for `nh os`, which left two things to
  # go wrong that only a real command can catch.
  #
  # nh takes the flake from NH_FLAKE, an absolute path baked into the system
  # environment at build time. A session started before the rebuild that moved
  # it keeps the old value for its whole life, so `nh os switch` goes looking
  # for a flake at wherever ~/nixos used to be and fails with an error about a
  # path the user never typed. Exporting it here from the value this wrapper was
  # built with means the config always beats the session.
  #
  # Worse once that is fixed: NH_FLAKE names .live, so a switch run from any
  # other worktree of the project builds the live one and reports success. The
  # guard below is the only thing standing between "I tested my change" and
  # having built somebody else's branch.
  os = pkgs.writeShellApplication {
    name = "os";
    runtimeInputs = with pkgs; [
      nh
      git
    ];
    text = ''
      # Both, because nh prefers NH_OS_FLAKE over NH_FLAKE and a session carrying
      # a stale value in either one would otherwise still win.
      flake="${liveFlake}"
      export NH_FLAKE="$flake"
      export NH_OS_FLAKE="$flake"

      sub=""
      extra=false
      for arg in "$@"; do
        case "$arg" in
          --) break ;;
          -*) continue ;;
        esac
        if [ -z "$sub" ]; then sub="$arg"; else extra=true; fi
      done

      # Only the subcommands that read the flake can build the wrong tree;
      # info, rollback and clean have nothing to disagree about.
      case "$sub" in
        switch | boot | test | build) ;;
        *) exec nh os "$@" ;;
      esac

      # A bare argument past the subcommand may be nh's [INSTALLABLE], or it may
      # be the value of one of its fifteen-odd value-taking flags — from here
      # the two are indistinguishable without a flag table that would drift out
      # of step with nh. So step aside instead: a guard that fails to fire costs
      # a warning, one that fires wrongly costs a refusal the user cannot argue
      # their way past.
      if [ "$extra" = true ]; then
        exec nh os "$@"
      fi

      top=$(git -C "$PWD" rev-parse --show-toplevel 2>/dev/null) || exec nh os "$@"
      live=$(realpath -e "$flake" 2>/dev/null) || exec nh os "$@"
      if [ "$top" = "$live" ]; then
        exec nh os "$@"
      fi

      # Both paths are physical — git reports one and realpath the other — so
      # the only tree that can reach here and still be unrelated is one in a
      # different project, where .live is the only answer there is anyway.
      project=$(dirname "$live")
      case "$top/" in
        "$project"/*) ;;
        *) exec nh os "$@" ;;
      esac

      cat >&2 <<EOF
      os: $flake points at $(basename "$live"), but you are in $(basename "$top").
          nh would build $(basename "$live"), not the tree you are standing in.

          make this tree live:  task-env live .
          or build this one:    nh os $sub .
      EOF
      exit 1
    '';
  };
in
{
  programs.kitty = {
    enable = true;
    font = {
      name = "SpaceMono Nerd Font";
      size = 12;
    };
    settings = {
      background = "#18162C";
      background_opacity = "0.75";
      dynamic_background_opacity = true;

      scrollback_lines = 10000;
      enable_audio_bell = false;
      window_padding_width = 8;
      confirm_os_window_close = 0;
    };
  };

  # cd but better
  programs.zoxide = {
    enable = true;
    options = [ "--cmd cd" ];
  };
  programs.fzf.enable = true; # fuzzy finder
  home.packages = with pkgs; [
    bat # cat but better
    eza # ls but better
    fd # find but better
    dust # du but better
    ripgrep # grep but better

    jq # JSON processor
    tealdeer # tldr of help pages

    os # nh os, refusing to build a worktree other than the live one
  ];

  programs.fish = {
    enable = true;

    shellAliases = {
      ls = "eza -lh --group-directories-first --icons=auto";
      lsa = "eza -lah --group-directories-first --icons=auto";
      ff = "fzf --preview 'bat --style=numbers --color=always {}'";
      cat = "bat -pp";
      fd = "fd -H";
    };

    shellAbbrs = {
      g = "git";
      lg = "lazygit";
      ns = "nix-shell -p";
      nr = "nix run nixpkgs#";
      mk = "mkdir -p";
    };

    functions = {
      lt = ''
        argparse 'L=' -- $argv
        or return

        set -l level 2
        set -q _flag_L; and set level $_flag_L

        set -l path .
        set -q argv[1]; and set path $argv[1]

        eza --tree --level=$level --long --icons --git $path
      '';
      mkcd = "test -n \"$argv[1]\"; and mkdir -p $argv[1]; and cd $argv[1]";
      fcd = ''
        set -l dir (fd --type d --hidden --exclude .git | fzf --preview "eza --tree --level=1 --icons {}")
        test -n "$dir"; and cd $dir
      '';
      bclone = ''
        set -l url $argv[1]
        if test -z "$url"
          echo "usage: bclone <url> [dir]" >&2
          return 2
        end

        set -l dir $argv[2]
        test -z "$dir"; and set dir (basename $url | string replace -r '\.git$' "")

        if test -e $dir
          echo "bclone: already exists: $dir" >&2
          return 1
        end

        set -l abs (realpath -m $dir)

        git clone --bare $url $abs/.bare
        or return 1

        # A bare clone carries no remote-tracking refs, so every commit would
        # count as unpushed until this is set and fetched — the same fix
        # task-env's migration notes apply by hand.
        git -C $abs/.bare config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
        and git -C $abs/.bare fetch origin
        or begin
          echo "bclone: cloned, but fetching remote-tracking refs failed" >&2
          return 1
        end

        set -l branch (git -C $abs/.bare symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | string replace 'origin/' "")
        if test -z "$branch"
          echo "bclone: could not determine the default branch" >&2
          return 1
        end

        # Absolute target: -C chdirs before running the command, so a
        # relative path here would resolve against .bare instead of $abs.
        git -C $abs/.bare worktree add $abs/$branch $branch
        or return 1

        ln -sfn $branch $abs/.live
        or return 1

        cd $abs/$branch
      '';
    };

    plugins = with pkgs.fishPlugins; [
      {
        name = "done";
        src = done.src;
      }
      {
        name = "sponge";
        src = sponge.src;
      }
      {
        name = "autopair";
        src = autopair.src;
      }
    ];

    interactiveShellInit = ''
      set -g fish_greeting ""
      set -g fish_prompt_pwd_dir_length 0

      # ── plugin settings ──
      set -g __done_min_cmd_duration 15000
      set -g __done_notify_sound 0
      # claude alongside the editors: every agent session runs well past 15s, so
      # done would announce each one on exit — a second report of something the
      # bar's environment beads have already said, and the one notification the
      # agent's own channel cannot be told not to send.
      set -g __done_exclude '^(nvim|lazygit|claude)'

      # ── git prompt config: set once, not on every render ──
      function _git_segment
          set -l branch (git symbolic-ref --short HEAD 2>/dev/null)
          or set branch (git rev-parse --short HEAD 2>/dev/null)
          test -z "$branch"; and return

          set -l dirty ""
          set -l changes (git status --porcelain --ignore-submodules=dirty 2>/dev/null)
          test (count $changes) -gt 0; and set dirty "•"

          printf ' [%s%s]' $branch $dirty
      end

      set -g rainbow_colors \
          "#55FF55" "#33FFBB" "#00DDFF" "#3399FF" "#5D5DFF" "#AA55FF" "#FF55FF" \
          "#FF77AA" "#FF9999" "#FF5555" "#FF884D" "#FFBB33" "#FFFF55" "#B6FF5D"
      set -g rainbow_color_count (count $rainbow_colors)
      set -g rainbow_color_index 1

      function fish_prompt
          set -l last_status $status

          set -g rainbow_color_index (math "$rainbow_color_index % $rainbow_color_count + 1")
          set -l accent $rainbow_colors[$rainbow_color_index]

          set_color $fish_color_autosuggestion
          printf '%s ' (date "+%H:%M:%S")

          set_color $accent
          printf '%s ' $USER

          set_color --bold $fish_color_cwd
          printf '%s' (prompt_pwd)
          set_color normal

          set_color "#FF5555"
          printf '%s' (_git_segment)

          if test $last_status -ne 0
              set_color red
              printf ' [%d]' $last_status
          end

          set_color normal

          if test $last_status -ne 0
              set_color red
          else
              set_color $accent
          end
          printf ' ❯ '
          set_color normal
      end
    '';
  };
}
