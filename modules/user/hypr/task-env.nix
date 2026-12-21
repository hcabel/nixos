{ pkgs, ... }:

let
  # Every git operation the desktop shell performs on a worktree goes through
  # here rather than through Process chains in QML. Branching is four sequential
  # git calls and deletion is five, each able to fail in a way the user has to be
  # told about; expressing that as nested QML signal handlers puts the error
  # handling in the one place it cannot be run by hand. This is also the seam a
  # work checkout overrides — it replaces one package instead of a QML file that
  # hot-reloads into the running bar.
  #
  # Every subcommand answers with one JSON object on stdout and exits 0, even
  # when reporting a refusal: the caller is a QML component that has to render
  # the reason, so a refusal is data rather than a failed process. A non-zero
  # exit means the invocation itself was wrong.
  #
  #   task-env list
  #     -> { projects: [ { dir, inLayout, trees: [ path ] } ] }
  #   task-env inspect <tree>
  #     -> { branch, dirty, unpushed }
  #   task-env branch <from> <name>
  #     -> { tree, branch } | { error }
  #   task-env remove <tree> [--force]
  #     -> { removed: { tree, branch } } | { error } | { error, tree, dirty, unpushed }
  #   task-env live [<tree>]
  #     -> { project, live, branch, previous } | { error }
  #
  # `remove` returns the three-field refusal when the tree holds work that is on
  # no remote: that is the one refusal the caller can clear, by asking and
  # retrying with --force. Every other refusal carries `error` alone and is
  # final, including the last working tree of a project, which --force does not
  # override because it is a structural rule rather than a safety prompt.
  #
  # `live` repoints the project's `.live` symlink, which decides which worktree
  # the machine is built from and which one `~/.claude` and the quickshell config
  # resolve through. It exists because the flip has to be `ln -sfn`: without -n,
  # a `.live` that already resolves to a directory is followed rather than
  # replaced, and the new link lands *inside* its own target. That is a one-
  # character mistake with no feedback, which is the kind this file exists to
  # take away from the caller. Repointing on environment switch is still
  # refused — this is an explicit act, never a side effect of changing task.
  #
  # Two files configure this, both read at call time so neither needs a rebuild:
  # `env-roots.json` for which roots `list` walks (written by
  # modules/user/quickshell/default.nix), and an optional executable `name-hook`
  # beside it, which `branch` passes the typed text and whose first line of
  # output becomes the branch name. Both live in $XDG_CONFIG_HOME/hcabel-shell.
  #
  # `unpushed` is only meaningful where the project has remote-tracking refs. A
  # bare clone made without a fetch refspec has none, and then every commit
  # counts as unpushed and every deletion asks for confirmation — which is why
  # converting a project sets `remote.origin.fetch` and fetches.
  task-env = pkgs.writeShellApplication {
    name = "task-env";
    runtimeInputs = with pkgs; [
      git
      jq
    ];
    text = ''
      usage() {
        cat >&2 <<'EOF'
      task-env <command> [args]

        list                     projects and their working trees, as JSON
        inspect <tree>           branch, dirty and unpushed state of one tree
        branch <from> <name>     create a working tree branched from <from>
        remove <tree> [--force]  remove a working tree and its local branch
        live [<tree>]            report, or repoint, the project's live tree
      EOF
        exit 2
      }

      # A refusal is a result the caller renders, not an error it has to catch.
      refuse() {
        jq -nc --arg error "$1" '{ error: $error }'
        exit 0
      }

      roots() {
        file="''${XDG_CONFIG_HOME:-$HOME/.config}/hcabel-shell/env-roots.json"
        [ -r "$file" ] || return 0
        jq -r '.roots[]? // empty' "$file" 2>/dev/null || true
      }

      # A working tree's project is the parent of its common git directory, so
      # the layout is read off where git says the repository is rather than
      # recognised by name. The same lookup answers whether the project is in the
      # layout at all: a plain checkout's common dir is its own .git, whose
      # parent is the working tree, and placing a new tree there would nest it
      # inside that tree.
      project_of() {
        git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null
      }

      cmd_list() {
        {
          while IFS= read -r root; do
            [ -d "$root" ] || continue

            # The root itself, then two levels of children — one walk covers a
            # root that is a project directory and a root that holds them.
            # Unquoted globs skip dot-entries, which is what keeps .bare out of
            # the list and stops a .live link listing its target a second time.
            for dir in "$root" "$root"/*/ "$root"/*/*/; do
              [ -d "$dir" ] || continue
              top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || continue
              [ -n "$top" ] && printf '%s\n' "$top"
            done
          done < <(roots)
        } | sort -u | while IFS= read -r top; do
          common=$(project_of "$top") || continue
          [ -n "$common" ] || continue
          bare=$(git -C "$common" rev-parse --is-bare-repository 2>/dev/null) || bare=false

          jq -nc \
            --arg dir "$(dirname "$common")" \
            --arg tree "$top" \
            --argjson inLayout "$bare" \
            '{ dir: $dir, tree: $tree, inLayout: $inLayout }'
        done | jq -sc '{
          projects: (group_by(.dir) | map({
            dir: .[0].dir,
            inLayout: .[0].inLayout,
            trees: (map(.tree) | sort)
          }))
        }'
      }

      cmd_inspect() {
        tree="''${1-}"
        [ -n "$tree" ] || usage
        git -C "$tree" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
          || refuse "not a working tree: $tree"

        branch=$(git -C "$tree" rev-parse --abbrev-ref HEAD 2>/dev/null || echo "")

        dirty=false
        if [ -n "$(git -C "$tree" status --porcelain 2>/dev/null)" ]; then
          dirty=true
        fi

        # Commits reachable from HEAD but from no remote-tracking ref. This is
        # deliberately stronger than `git branch -d`, which accepts a branch
        # merged locally but never pushed — the one case that silently loses
        # work here. It depends on the project having remote-tracking refs at
        # all: a bare clone made without a fetch refspec has none, and then
        # every commit counts as unpushed.
        unpushed=false
        count=$(git -C "$tree" rev-list --count HEAD --not --remotes 2>/dev/null || echo 0)
        if [ "''${count:-0}" -gt 0 ] 2>/dev/null; then
          unpushed=true
        fi

        jq -nc \
          --arg branch "$branch" \
          --argjson dirty "$dirty" \
          --argjson unpushed "$unpushed" \
          '{ branch: $branch, dirty: $dirty, unpushed: $unpushed }'
      }
      cmd_branch() {
        from="''${1-}"
        input="''${2-}"
        { [ -n "$from" ] && [ -n "$input" ]; } || usage
        git -C "$from" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
          || refuse "not a working tree: $from"

        common=$(project_of "$from")
        [ -n "$common" ] || refuse "cannot locate the repository for: $from"
        project=$(dirname "$common")

        bare=$(git -C "$common" rev-parse --is-bare-repository 2>/dev/null) || bare=false
        if [ "$bare" != true ]; then
          refuse "$project is not in the worktree layout: its repository holds its own working tree, so a new tree would nest inside it"
        fi

        # The hook decides the name on submit and nothing before it, so the
        # caller has no path to show until this returns. Absent means identity.
        hook="''${XDG_CONFIG_HOME:-$HOME/.config}/hcabel-shell/name-hook"
        if [ -x "$hook" ]; then
          raw=$("$hook" "$input") || refuse "naming command failed for: $input"
        else
          raw="$input"
        fi

        name=$(printf '%s\n' "$raw" | head -n 1)
        [ -n "$name" ] || refuse "naming command returned no name for: $input"
        git check-ref-format --branch "$name" >/dev/null 2>&1 \
          || refuse "not a usable branch name: $name"

        # The branch keeps the name verbatim — slashes are idiomatic there — while
        # the directory flattens them, or the tree nests a level deeper and drops
        # out of the two-level scan.
        target="$project/''${name//\//-}"

        if [ -e "$target" ]; then
          refuse "already exists: $target"
        fi
        if git -C "$common" show-ref --verify --quiet "refs/heads/$name"; then
          refuse "branch already exists: $name"
        fi

        head=$(git -C "$from" rev-parse HEAD) || refuse "$from has no commit to branch from"
        git -C "$common" worktree add -q -b "$name" "$target" "$head" \
          || refuse "could not create the working tree at $target"

        jq -nc --arg tree "$target" --arg branch "$name" '{ tree: $tree, branch: $branch }'
      }
      cmd_remove() {
        tree=""
        force=false
        for arg in "$@"; do
          case "$arg" in
            --force) force=true ;;
            *)
              if [ -z "$tree" ]; then tree="$arg"; else usage; fi
              ;;
          esac
        done
        [ -n "$tree" ] || usage

        git -C "$tree" rev-parse --is-inside-work-tree >/dev/null 2>&1 \
          || refuse "not a working tree: $tree"
        top=$(git -C "$tree" rev-parse --show-toplevel)
        common=$(project_of "$tree")
        [ -n "$common" ] || refuse "cannot locate the repository for: $tree"

        # The bare repository is itself an entry in this listing and the only one
        # with no HEAD line, so counting HEAD lines counts working trees.
        count=$(git -C "$common" worktree list --porcelain | grep -c '^HEAD ' || true)
        if [ "''${count:-0}" -le 1 ]; then
          refuse "$(dirname "$common") has only this working tree left, and a project must keep one to branch from"
        fi

        # Reuses inspect rather than repeating the checks, so the state the user
        # is asked to confirm cannot drift from the state that is reported.
        state=$(cmd_inspect "$top")
        dirty=$(printf '%s' "$state" | jq -r '.dirty // false')
        unpushed=$(printf '%s' "$state" | jq -r '.unpushed // false')
        branch=$(printf '%s' "$state" | jq -r '.branch // ""')

        if [ "$force" != true ] && { [ "$dirty" = true ] || [ "$unpushed" = true ]; }; then
          jq -nc \
            --arg tree "$top" \
            --argjson dirty "$dirty" \
            --argjson unpushed "$unpushed" \
            '{ error: "holds work that is on no remote", tree: $tree, dirty: $dirty, unpushed: $unpushed }'
          exit 0
        fi

        # --force unconditionally because the gate above is the decision point:
        # an untracked file already counts as dirty, so anything reaching here is
        # either clean or confirmed.
        git -C "$common" worktree remove --force "$top" \
          || refuse "could not remove the working tree at $top"

        removed_branch=false
        if [ -n "$branch" ] && [ "$branch" != HEAD ]; then
          if git -C "$common" branch -D "$branch" >/dev/null 2>&1; then
            removed_branch=true
          fi
        fi

        jq -nc \
          --arg tree "$top" \
          --arg branch "$branch" \
          --argjson removedBranch "$removed_branch" \
          '{ removed: { tree: $tree, branch: (if $removedBranch then $branch else null end) } }'
      }

      cmd_live() {
        tree="''${1-$PWD}"

        # Tests the answer rather than the exit status: inside a bare repository
        # this succeeds and prints false, and only --show-toplevel then fails —
        # under errexit that aborts with git's message and no JSON at all, which
        # is the one thing every command here promises not to do.
        inside=$(git -C "$tree" rev-parse --is-inside-work-tree 2>/dev/null) || inside=false
        [ "$inside" = true ] || refuse "not a working tree: $tree"
        top=$(git -C "$tree" rev-parse --show-toplevel)

        common=$(project_of "$top")
        [ -n "$common" ] || refuse "cannot locate the repository for: $tree"
        project=$(dirname "$common")

        bare=$(git -C "$common" rev-parse --is-bare-repository 2>/dev/null) || bare=false
        if [ "$bare" != true ]; then
          refuse "$project is not in the worktree layout: its repository holds its own working tree, so there is no choice of live tree to make"
        fi

        link="$project/.live"
        if [ -e "$link" ] && [ ! -L "$link" ]; then
          refuse "$link exists and is not a symlink, so it is not this command's to replace"
        fi

        current=""
        if [ -L "$link" ]; then
          current=$(realpath -e "$link" 2>/dev/null) || current=""
        fi

        previous=""
        if [ "$#" -eq 0 ]; then
          [ -n "$current" ] || refuse "$link does not resolve to a working tree"
        else
          # Relative, so the link survives the project directory being moved —
          # which converting to this layout did once already. -n is what makes
          # this a command rather than a one-liner: without it an existing
          # .live is followed instead of replaced, and the new link lands
          # inside its own target.
          ln -sfn "$(basename "$top")" "$link" \
            || refuse "could not point $link at $top"
          previous="$current"
          current=$(realpath -e "$link" 2>/dev/null) \
            || refuse "$link does not resolve to a working tree"
        fi

        branch=$(cmd_inspect "$current" | jq -r '.branch // ""')

        jq -nc \
          --arg project "$project" \
          --arg live "$current" \
          --arg branch "$branch" \
          --arg previous "$previous" \
          '{ project: $project, live: $live, branch: $branch,
             previous: (if $previous == "" then null else $previous end) }'
      }

      cmd="''${1-}"
      [ -n "$cmd" ] || usage
      shift

      case "$cmd" in
        list) cmd_list "$@" ;;
        inspect) cmd_inspect "$@" ;;
        branch) cmd_branch "$@" ;;
        remove) cmd_remove "$@" ;;
        live) cmd_live "$@" ;;
        *) usage ;;
      esac
    '';
  };
in
{
  home.packages = [ task-env ];
}
