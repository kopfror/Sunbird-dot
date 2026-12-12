#!/usr/bin/env bash
# Sunbird updates (Settings > About).
#   sunbird-update.sh check   is there a newer Sunbird on GitHub?
#   sunbird-update.sh apply   get it, then reload Hyprland's config and the shell
# Sunbird is a git clone that ~/.config/quickshell/sunbird points to (scripts/install.sh). An update moves it
# forward to its remote branch: the upstream of the branch it is on, or the remote's default branch when it
# is not on a branch. Prints key=value lines: status=uptodate|available|updated|error, behind=N, latest=<sha>,
# message=<why, for errors>. Never merges or throws away anything: local edits or a history that went another
# way stop it with a message.
# Run in a terminal it says the same in plain sentences, so it works as a manual update too:
#   curl -fsSL https://raw.githubusercontent.com/kopfror/Sunbird-dot/main/scripts/sunbird-update.sh | bash -s apply

dir="${SUNBIRD_DIR:-$HOME/.config/quickshell/sunbird}"
export GIT_TERMINAL_PROMPT=0

tty=; [ -t 1 ] && tty=1
behind=0; latest=
out() {
    [ "$1" = latest ] && latest="$2"
    if [ -z "$tty" ]; then printf '%s=%s\n' "$1" "$2"; return; fi
    case "$1=$2" in
        status=uptodate)  echo "Sunbird is up to date." ;;
        status=available) echo "$behind new change(s) for Sunbird. Run it again with \"apply\" to install them." ;;
        status=updated)   echo "Sunbird is updated to $latest. Reloading Hyprland and the shell." ;;
        message=*)        echo "Not updated: $2" ;;
    esac
}
fail() { out status error; out message "$1"; exit 1; }

g() { git -C "$dir" "$@"; }

g rev-parse --git-dir >/dev/null 2>&1 || fail "Sunbird is not a git copy, so it cannot update itself"

remote="$(g config "branch.$(g symbolic-ref -q --short HEAD 2>/dev/null).remote" 2>/dev/null)"
[ -n "$remote" ] || remote=origin
timeout 30 git -C "$dir" fetch -q "$remote" 2>/dev/null || fail "Could not reach GitHub. Check the internet connection."

# What to update to
target="$(g rev-parse -q --verify '@{upstream}' 2>/dev/null)"
if [ -z "$target" ]; then
    def="$(g symbolic-ref -q "refs/remotes/$remote/HEAD" 2>/dev/null)"
    [ -n "$def" ] || def="refs/remotes/$remote/main"
    target="$(g rev-parse -q --verify "$def" 2>/dev/null)"
fi
[ -n "$target" ] || fail "No update branch found for this copy"

head="$(g rev-parse HEAD)"
behind="$(g rev-list --count "HEAD..$target")"
out latest "$(g rev-parse --short "$target")"
out behind "$behind"

if [ "$behind" = 0 ]; then
    out status uptodate
    exit 0
fi
g merge-base --is-ancestor "$head" "$target" \
    || fail "This copy has its own changes that are not on GitHub, so it was left as it is"

if [ "$1" != apply ]; then
    out status available
    exit 0
fi

# ── apply ──
g diff --quiet && g diff --cached --quiet \
    || fail "Some Sunbird files were changed on this computer, so it was left as it is"

if g symbolic-ref -q HEAD >/dev/null; then
    g merge -q --ff-only "$target" >/dev/null 2>&1 || fail "The update could not be applied"
else
    g checkout -q --detach "$target" 2>/dev/null || fail "The update could not be applied"
fi

out status updated
[ -n "$SUNBIRD_UPDATE_NORELOAD" ] && exit 0   # tests

# New key bindings, rules and autostart entries (the autostart list itself runs at the next login)
hyprctl reload >/dev/null 2>&1
# The shell picks up the new files
setsid "$dir/scripts/reload-shell.sh" >/dev/null 2>&1 < /dev/null &
exit 0
