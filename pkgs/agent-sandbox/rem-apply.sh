# rem-apply: inside the sandbox, ask the host to apply the agent's last commits (the user's config
# and, if cloned, rem; the rem-apply user service, rem-apply-ui) and wait for the result.
# Usage: rem-apply
# Exit status: 0 applied, 1 failed, 2 cancelled by the user. Set by default.nix: $applyUnitPath,
# $hostRemInside.

for repo in "$HOME/nixos-config" "$HOME/rem"; do
  [ -e "$repo/.git" ] || continue
  # rem takes part only while the user has it (rem-apply-ui skips it too).
  [ "$repo" != "$HOME/rem" ] || [ -d "$hostRemInside" ] || continue
  cd "$repo"
  if [ -n "$(git status --porcelain)" ]; then
    echo "Uncommitted changes in $repo: commit them first; rem-apply applies the last commit." >&2
    exit 1
  fi
  # Put the agent's commits on top of the user's latest main, in case it did not pull.
  git fetch --quiet origin
  if ! git merge-base --is-ancestor origin/main HEAD; then
    if git rebase --quiet origin/main; then
      echo "Rebased your commits in $repo onto the user's new commits in main."
    else
      git rebase --abort 2>/dev/null || true
      echo "Your commits in $repo conflict with new commits in the user's main:" \
        "run 'git pull --rebase' there, resolve the conflicts and rem-build again." >&2
      exit 1
    fi
  fi
done

# The start job ends when the service does, even if it is killed, so this cannot hang.
# (The unit's own properties are lost when systemd unloads it after a successful run.)
since=$(date +%s)
job=$(busctl --user call org.freedesktop.systemd1 "$applyUnitPath" \
  org.freedesktop.systemd1.Unit Start s replace | cut -d'"' -f2)
echo "Waiting for the user to review and approve the change..."
while busctl --user get-property org.freedesktop.systemd1 "$job" \
  org.freedesktop.systemd1.Job State >/dev/null 2>&1; do
  sleep 2
done
sleep 1 # let the journal catch up

output=$(journalctl --user -q -o cat SYSLOG_IDENTIFIER=rem-apply-ui --since "@$since" || true)
grep -v '^RESULT=' <<<"$output" || true
case "$(grep '^RESULT=' <<<"$output" | tail -n 1)" in
RESULT=applied) echo "Applied." ;;
RESULT=cancelled) echo "The user cancelled." && exit 2 ;;
*) echo "Failed (details above)." && exit 1 ;;
esac
