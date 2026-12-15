# Legacy Git worktree helpers.
# Herdr owns the primary worktree workflow; these remain available as a fallback.
#
# Layout: `gwtInit` makes a bare clone; worktrees live as subdirectories of it,
# named after their branch. Scripts that create worktrees print the new path on
# stdout (all git chatter goes to stderr) so the zsh wrappers can cd into it.

{ pkgs, ... }:

let
  lib = ''
    die() { echo "$*" >&2; exit 1; }
    need() { command -v "$1" >/dev/null 2>&1 || die "$1 not found"; }

    require_bare_root() {
      [[ $(git rev-parse --is-bare-repository 2>/dev/null) == true \
        && $(git rev-parse --absolute-git-dir) == "$(pwd -P)" ]] \
        || die "Cannot run gwt command outside bare repository root"
    }

    bare_root() {
      git worktree list --porcelain \
        | awk '/^worktree /{p=substr($0,10)} /^bare$/{print p; exit}'
    }

    # "<path>\t<branch|(bare)|(detached)>" per worktree
    list_worktrees() {
      git worktree list --porcelain | awk '
        /^worktree /{p=substr($0,10); l=""}
        /^bare$/{l="(bare)"}
        /^detached$/{l="(detached)"}
        /^branch /{l=substr($0,19)}
        /^$/{if(p!="")print p "\t" l; p=""}
        END{if(p!="")print p "\t" l}'
    }

    worktree_for_branch() {
      list_worktrees | awk -F'\t' -v b="$1" '$2==b{print $1; exit}'
    }

    has_local() { git show-ref -q --verify "refs/heads/$1"; }

    # origin if present; glab may add extra remotes that sort first
    pick_remote() {
      if git remote | grep -qx origin; then echo origin; else git remote | head -n 1; fi
    }

    # Local heads in a bare clone are snapshots from clone time; catch up if possible.
    ff_upstream() {
      if git -C "$1" rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
        git -C "$1" merge -q --ff-only '@{u}' >&2 \
          || echo "warning: $1 not fast-forwarded to its upstream" >&2
      fi
    }

    # Print the worktree for branch $1, creating it from local or $2/$1.
    checkout_branch() {
      local b=$1 remote=$2 existing
      existing=$(worktree_for_branch "$b")
      if [[ -n $existing ]]; then echo "$existing"; return; fi
      if has_local "$b"; then
        git worktree add -q "$b" "$b" >&2 || die "Failed to create worktree"
        ff_upstream "$b"
      else
        git worktree add -q --track -b "$b" "$b" "$remote/$b" >&2 \
          || die "Failed to create worktree"
      fi
      echo "$PWD/$b"
    }
  '';

  mk =
    name: text:
    pkgs.writeShellApplication {
      inherit name;
      runtimeInputs = [
        pkgs.fzf
        pkgs.jq
      ];
      text = lib + text;
    };

  gwtInit = mk "gwtInit" ''
    [[ $# -ge 1 ]] || die "Usage: gwtInit <url> [name]"
    url=$1
    name=''${2:-$(basename "$url")}
    git clone --bare "$url" "$name" >&2 || die "Failed to clone repository"
    cd "$name"
    git config remote.origin.fetch '+refs/heads/*:refs/remotes/origin/*'
    git fetch -q origin
    git remote set-head origin --auto >/dev/null || true
    git for-each-ref --format='%(refname:short)' refs/heads | while read -r b; do
      git branch -q --set-upstream-to="origin/$b" "$b" || true
    done
    echo "$PWD"
  '';

  gwtBare = mk "gwtBare" ''
    root=$(bare_root)
    [[ -n $root ]] || die "No bare repository found"
    echo "$root"
  '';

  gwtBranch = mk "gwtBranch" ''
    sel=$(list_worktrees | fzf --delimiter='\t') || exit 1
    echo "''${sel%%$'\t'*}"
  '';

  gwtNewBranch = mk "gwtNewBranch" ''
    require_bare_root
    [[ $# -eq 2 ]] || die "Usage: gwtNewBranch <branch> <baseBranch>"
    branch=$1
    base=$2
    has_local "$branch" && die "Branch $branch already exists"
    remote=$(pick_remote)
    start=$base
    if [[ -n $remote ]]; then
      git fetch -q "$remote" || echo "warning: fetch from $remote failed" >&2
      if git show-ref -q --verify "refs/remotes/$remote/$base"; then
        start=$remote/$base
      fi
    fi
    git rev-parse -q --verify "$start^{commit}" >/dev/null || die "Unknown base branch: $base"
    git worktree add -q --no-track -b "$branch" "$branch" "$start" >&2 \
      || die "Failed to create worktree"
    if [[ -n $remote ]] && ! git push -q -u "$remote" "$branch" >&2; then
      echo "warning: push failed; later run: git push -u $remote $branch" >&2
    fi
    echo "$PWD/$branch"
  '';

  gwtCheckoutBranch = mk "gwtCheckoutBranch" ''
    require_bare_root
    remote=$(pick_remote)
    [[ -n $remote ]] || die "No git remote found"
    git fetch -q --prune "$remote" || die "Failed to fetch $remote"
    branch=$(git for-each-ref --format='%(refname:lstrip=3)' "refs/remotes/$remote" \
      | grep -vx HEAD | fzf) || exit 1
    checkout_branch "$branch" "$remote"
  '';

  gwtDeleteBranch = mk "gwtDeleteBranch" ''
    require_bare_root
    force=false
    case "''${1:-}" in
      -f | --force) force=true ;;
      "") ;;
      *) die "Usage: gwtDeleteBranch [-f|--force]" ;;
    esac
    sel=$(list_worktrees | awk -F'\t' '$2!="(bare)"' | fzf --delimiter='\t') || exit 1
    path=''${sel%%$'\t'*}
    branch=''${sel#*$'\t'}
    if $force; then
      git worktree remove --force "$path" || die "Failed to remove worktree"
    else
      git worktree remove "$path" \
        || die "Failed to remove worktree (uncommitted changes? use -f to discard)"
    fi
    [[ $branch == "(detached)" ]] && exit 0
    if [[ $branch == "$(git symbolic-ref -q --short HEAD)" ]]; then
      echo "Kept branch $branch: it is the bare repo's HEAD" >&2
      exit 0
    fi
    if $force; then
      git branch -D "$branch" || die "Failed to delete branch"
    else
      git branch -d "$branch" \
        || die "Kept unmerged branch $branch; delete with: git branch -D $branch"
    fi
  '';

  gwtCheckoutPR = mk "gwtCheckoutPR" ''
    require_bare_root
    need gh
    pr=$(gh pr list --limit 100 \
      | fzf --preview 'GH_FORCE_TTY=100% gh pr view {1}' --preview-window down \
      | cut -f1) || exit 1
    [[ -n $pr ]] || die "Missing PR"
    info=$(gh pr view "$pr" --json headRefName,isCrossRepository \
      --jq '[.headRefName, .isCrossRepository] | @tsv')
    branch=''${info%%$'\t'*}
    cross=''${info#*$'\t'}
    if [[ $cross == false ]]; then
      remote=$(pick_remote)
      [[ -n $remote ]] || die "No git remote found"
      git fetch -q "$remote" "+refs/heads/$branch:refs/remotes/$remote/$branch" \
        || die "Branch $branch not found on $remote"
      checkout_branch "$branch" "$remote"
      exit 0
    fi
    # Fork PR: let gh set up the fork remote and branch inside a fresh worktree.
    dir=pr-$pr
    if [[ -d $dir ]]; then echo "$PWD/$dir"; exit 0; fi
    git worktree add -q --detach "$dir" >&2 || die "Failed to create worktree"
    if ! (cd "$dir" && gh pr checkout "$pr" >&2); then
      git worktree remove --force "$dir"
      die "gh pr checkout $pr failed"
    fi
    echo "$PWD/$dir"
  '';

  gwtCheckoutMR = mk "gwtCheckoutMR" ''
    require_bare_root
    need glab
    remote=$(pick_remote)
    [[ -n $remote ]] || die "No git remote found"
    mr_id=$(glab mr list \
      | fzf --ansi --preview 'glab mr view {1}' --preview-window down \
      | awk '{print $1}' | sed 's/^!//') || exit 1
    [[ -n $mr_id ]] || die "Missing MR id"
    info=$(glab mr view "$mr_id" -F json \
      | jq -r '[.source_branch, (.source_project_id != .target_project_id)] | @tsv')
    mr_branch=''${info%%$'\t'*}
    cross=''${info#*$'\t'}
    [[ -n $mr_branch && $mr_branch != null ]] || die "Failed to resolve MR source branch"
    if [[ $cross == true ]]; then
      # Fork MR: let glab set up the fork remote and branch inside a fresh worktree.
      dir=mr-$mr_id
      if [[ -d $dir ]]; then echo "$PWD/$dir"; exit 0; fi
      git worktree add -q --detach "$dir" >&2 || die "Failed to create worktree"
      if ! (cd "$dir" && glab mr checkout "$mr_id" >&2); then
        git worktree remove --force "$dir"
        die "glab mr checkout $mr_id failed"
      fi
      echo "$PWD/$dir"
      exit 0
    fi
    # Fetch the exact ref so it exists even if the remote's refspec is narrow
    git fetch -q "$remote" "+refs/heads/$mr_branch:refs/remotes/$remote/$mr_branch" \
      || die "Branch $mr_branch not found on $remote"
    checkout_branch "$mr_branch" "$remote"
  '';
in
{
  home.packages = [
    gwtInit
    gwtBare
    gwtBranch
    gwtNewBranch
    gwtCheckoutBranch
    gwtDeleteBranch
    gwtCheckoutPR
    gwtCheckoutMR
  ];

  programs.zsh = {
    shellAliases = {
      gwt = "git worktree";
      gwtls = "git worktree list";
      gwt-init = "gwt_init";
      gwtb = "gwt_bare";
      gwtt = "gwt_branch";
      vgwt = "gwt_view";
      gwt-new = "gwt_new";
      gwt-checkout = "gwt_checkout";
      gwt-pr = "gwt_pr";
      gwt-mr = "gwt_mr";
      gwt-delete = "gwt_delete";
    };

    initContent = ''
      # Legacy Git worktree functions. Prefer Herdr's built-in worktree UI.
      _gwt_cd() {
        local dir
        dir=$("$@") || return
        if [[ -d $dir ]]; then
          cd "$dir"
        else
          echo "Directory not found: $dir" >&2
          return 1
        fi
      }
      gwt_init() { _gwt_cd gwtInit "$@"; }
      gwt_bare() { _gwt_cd gwtBare; }
      gwt_branch() { _gwt_cd gwtBranch; }
      gwt_view() { _gwt_cd gwtBranch && nvim .; }
      gwt_new() { _gwt_cd gwtNewBranch "$@"; }
      gwt_checkout() { _gwt_cd gwtCheckoutBranch; }
      gwt_pr() { _gwt_cd gwtCheckoutPR; }
      gwt_mr() { _gwt_cd gwtCheckoutMR; }
      gwt_delete() { gwtDeleteBranch "$@"; }
    '';
  };
}
