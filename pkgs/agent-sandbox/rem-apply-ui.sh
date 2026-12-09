# rem-apply-ui: host side of rem-apply (the rem-apply user service). Copies the agent's last
# commit into the user's repo as branch `agente` (git bundle), builds exactly that commit (system and
# Home Manager) in a minimal sandbox, asks through Omarchy's notifications (buttons), shows the
# summary and the change in Zed, and gets root through pkexec (Omarchy's polkit prompt). Ends with a
# RESULT= line in the journal, where the client reads it with the rest of the output.
# Usage: rem-apply-ui
# Set by default.nix: $hostName, $agentSandbox, $applySwitch, $agentRepoInBuild, $zeditor, $bash.

repo=$HOME/nixos-config
state=$HOME/.local/state/rem-apply
wt=$state/review # the user's review checkout (git worktree of the user's repo)
log=$state/log
title="Cambios del agente"
summary_file=$state/RESUMEN.md
toplevel="nixosConfigurations.$hostName.config.system.build.toplevel"
activation="homeConfigurations.\"marco@$hostName\".activationPackage"
# Home Manager's current generation (the link its activation updates).
home_current=$HOME/.local/state/home-manager/gcroots/current-home
mkdir -p "$state"
: >"$log"

# Omarchy's notifications. Progress replaces the previous progress notification.
notify_id=0
notify() {
  notify_id=$(notify-send --app-name="$title" --print-id --replace-id="$notify_id" \
    "$@" "$title" "$body" 2>/dev/null) || notify_id=0
}
busy() { body=$1 notify --urgency=low; }
# Opens Zed in its own scope: processes left in this service are killed when it ends.
zed() { systemd-run --user --scope --collect --quiet "$zeditor" "$@" >/dev/null 2>&1 || true; }
# Text from the agent's commits and the build: no control characters (terminal escapes).
clean() { LC_ALL=C tr -d '\000-\010\013-\037\177'; }
# A run that doesn't apply leaves no `agente` branch behind (the agent could fetch it).
drop_branch() { git -C "$repo" update-ref -d refs/heads/agente 2>/dev/null || true; }
fail() {
  drop_branch
  printf '%s\n' "$1"
  tail -n 40 "$log" | clean
  echo "RESULT=failed"
  # The log outlives the run; the button opens it, without keeping the agent waiting.
  cp "$log" "$state/error.log"
  systemd-run --user --collect --quiet "$bash" -c '
    [ "$(notify-send --app-name="$1" --urgency=critical --wait --action=log="Ver registro" "$1" "$2")" = log ] &&
      exec "$4" "$3"' rem-apply-error "$title" "$1" "$state/error.log" "$zeditor" || true
  exit 1
}
cleanup() {
  git -C "$repo" worktree remove --force "$wt" 2>/dev/null || true
  rm -f "$state/agente.bundle"
}
trap cleanup EXIT

# Installed programs of a profile (the system's sw or Home Manager's home-path), as
# "name version" lines.
programs() {
  [ -e "$1" ] || return 0
  nix-store -q --references "$(readlink -f "$1")" | sed -E 's|^/nix/store/[a-z0-9]{32}-||' | awk '
    { name = $0; ver = ""
      if (match($0, /-[0-9]/)) { name = substr($0, 1, RSTART - 1); ver = substr($0, RSTART + 1) }
      sub(/-(bin|out|man|dev|lib|doc|info|data)$/, "", ver)
      print name, ver }' | sort -u
}
# Added, removed and changed programs between two profiles, at most 15 lines.
program_changes() {
  awk '
    NR == FNR { old[$1] = $2; next }
    { new[$1] = $2 }
    END {
      for (p in new) if (!(p in old)) print "+ " p " " new[p]
      for (p in old) if (!(p in new)) print "− " p " " old[p]
      for (p in new) if ((p in old) && old[p] != new[p]) print "↻ " p " " old[p] " → " new[p]
    }' <(programs "$1") <(programs "$2") | sort -k2 | awk '
    NR <= 15 { print } END { if (NR > 15) print "… y " NR - 15 " más" }'
}

# Builds the system ($out) and Home Manager ($home_out) generations of the agent's commit.
build() {
  local flake outs
  sha=$(git -C "$repo" rev-parse agente)
  flake="git+file://$repo?rev=$sha"
  busy "Construyendo el sistema…"
  outs=$("$agentSandbox" --build nix build --no-link --print-out-paths \
    "$flake#$toplevel" "$flake#$activation" 2>>"$log") ||
    fail "La configuración del agente no se pudo construir."
  out=$(grep -E '^/nix/store/[a-z0-9]{32}-nixos-system-[^/]+$' <<<"$outs") ||
    fail "La construcción no devolvió una generación del sistema."
  home_out=$(grep -E '^/nix/store/[a-z0-9]{32}-home-manager-generation$' <<<"$outs") ||
    fail "La construcción no devolvió una generación de Home Manager."
}

# Writes the full summary to $summary_file (opened in Zed with the change) and a short one
# to $body (the notification). $1: a note for the top of both, or empty.
summary() {
  local commits files kernel_old kernel_new home_old changes system apps
  commits=$(git -C "$repo" log --format=%s main..agente | head -n 8 | cut -c1-100 | clean)
  files=$(git -C "$repo" diff --name-only main agente)
  home_old=$(readlink -f "$home_current" || true)
  {
    echo "# $title"
    echo
    [ -z "$1" ] || printf '_%s_\n\n' "$1"
    echo "## Commits"
    echo
    if [ -n "$commits" ]; then awk '{ print "- " $0 }' <<<"$commits"; else echo "(ninguno nuevo)"; fi
    echo
    echo "Archivos cambiados: $(grep -c . <<<"$files" || true)"
    echo
    echo "## Sistema"
    echo
    if [ "$out" = "$(readlink -f /run/current-system)" ]; then
      system="sin cambios"
      echo "Sin cambios."
    else
      system="cambia (pide contraseña)"
      changes=$(program_changes /run/current-system/sw "$out/sw" | clean)
      echo "${changes:-Sin cambios de programas.}" | awk '{ print "    " $0 }'
      kernel_old=$(basename "$(dirname "$(readlink -f /run/current-system/kernel)")" | cut -d- -f2-)
      kernel_new=$(basename "$(dirname "$(readlink -f "$out/kernel")")" | cut -d- -f2-)
      if [ "$kernel_old" != "$kernel_new" ]; then
        echo
        echo "**Kernel:** ${kernel_old#*-} → ${kernel_new#*-}"
      fi
    fi
    echo
    echo "## Apps"
    echo
    if [ "$home_out" = "$home_old" ]; then
      apps="sin cambios"
      echo "Sin cambios."
    else
      apps="cambian"
      changes=$(program_changes "$home_old/home-path" "$home_out/home-path" | clean)
      echo "${changes:-Sin cambios de programas.}" | awk '{ print "    " $0 }'
    fi
  } >"$summary_file"
  body="Sistema: $system. Apps: $apps."
  [ -z "$1" ] || body="$1 $body"
}

# Bring the agent's last commit into the user's repo (data only, through a bundle).
"$agentSandbox" --build \
  git -C "$agentRepoInBuild" bundle create - HEAD >"$state/agente.bundle" 2>>"$log" ||
  fail "No se pudo leer el repo del agente."
git -C "$repo" -c transfer.fsckObjects=true fetch --quiet --no-tags --no-write-fetch-head \
  "$state/agente.bundle" +HEAD:refs/heads/agente 2>>"$log" ||
  fail "No se pudieron traer los cambios del agente."
git -C "$repo" merge-base --is-ancestor main agente ||
  fail "El agente no partió de tu main actual: tiene que hacer 'git pull --rebase'."

# Review checkout: main plus the agent's changes, uncommitted, so Zed shows them as changes.
git -C "$repo" worktree remove --force "$wt" 2>/dev/null || true
git -C "$repo" worktree prune
git -C "$repo" worktree add --quiet --detach "$wt" main 2>>"$log"
git -C "$wt" restore --source=agente --worktree -- .

build
summary ""
while true; do
  # A notification that stays until answered. No default: applying needs the click on
  # "Aplicar"; closing the notification cancels.
  choice=$(notify-send --app-name="$title" --urgency=critical --wait \
    --action=review="Revisar en Zed" --action=apply="Aplicar" --action=cancel="Cancelar" \
    "$title" "$body" 2>>"$log") || choice=
  case "$choice" in
    apply)
      # Edits made in Zed become a commit on top of the agent's, then rebuild and ask again.
      git -C "$wt" add -A
      tree=$(git -C "$wt" write-tree)
      if [ "$tree" != "$(git -C "$repo" rev-parse 'agente^{tree}')" ]; then
        edit=$(git -C "$repo" commit-tree "$tree" -p agente -m "Edits made while reviewing the agent's change")
        git -C "$repo" update-ref refs/heads/agente "$edit"
        build
        summary "Incluye tus cambios hechos en Zed."
        continue
      fi
      break
      ;;
    review)
      # Project settings in .zed/ can make Zed run commands: then show only the diff.
      if git -C "$repo" diff --name-only main agente | grep -q '^\.zed/'; then
        git -C "$repo" diff main agente >"$state/cambios.diff"
        zed "$summary_file" "$state/cambios.diff"
      else
        zed "$wt" "$summary_file"
      fi
      ;;
    *)
      drop_branch
      echo "RESULT=cancelled"
      body="Cancelado." notify --urgency=low --expire-time=5000
      exit 0
      ;;
  esac
done

# Only what changed: the system needs the password, Home Manager runs as the user. Its
# activation keeps this service running (X-RestartIfChanged=false below).
done_msg="Sin cambios que aplicar."
if [ "$out" != "$(readlink -f /run/current-system)" ]; then
  busy "Aplicando…"
  # The label Omarchy's prompt shows for this command (its next pkexec prompt, within 60 s).
  /run/current-system/sw/bin/omarchy-shell -q omarchy.polkit expect \
    "$applySwitch $out" "Aplicar los cambios del agente al sistema" >/dev/null 2>&1 || true
  /run/wrappers/bin/pkexec "$applySwitch" "$out" >>"$log" 2>&1 ||
    fail "No se pudo aplicar la configuración del sistema."
  done_msg="Configuración aplicada."
fi
if [ "$home_out" != "$(readlink -f "$home_current" || true)" ]; then
  "$home_out/activate" >>"$log" 2>&1 ||
    fail "No se pudo aplicar la configuración de las apps."
  done_msg="Configuración aplicada."
fi

echo "Applied $(git -C "$repo" rev-parse --short agente): $out $home_out"
echo "RESULT=applied"

# main follows what is now running. The checkout only moves if it is on main.
if [ "$(git -C "$repo" symbolic-ref --short -q HEAD)" != main ]; then
  git -C "$repo" update-ref refs/heads/main agente
elif ! git -C "$repo" merge --ff-only --quiet agente 2>>"$log"; then
  body="Aplicado, pero no pude avanzar main a 'agente' (¿cambios sin commitear en ~/nixos-config?)." \
    notify --urgency=critical
  exit 0
fi
body=$done_msg notify --urgency=normal --expire-time=5000
