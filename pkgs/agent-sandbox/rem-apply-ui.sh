# rem-apply-ui: host side of rem-apply (the rem-apply user service). Copies the agent's last
# commits into the user's repos as branch `agente` (git bundle): their config ($hostRepo) and,
# when the user and the agent both have it, the rem checkout ($hostRem). Builds exactly those commits
# (system and Home Manager: the config with that rem) in a minimal sandbox, asks through Omarchy's
# notifications (buttons), shows the summary and the changes in Zed, and gets root through pkexec
# (Omarchy's polkit prompt). Ends with a RESULT= line in the journal, where the client reads it with
# the rest of the output.
# Usage: rem-apply-ui
# Set by default.nix: $hostName, $user, $hostRepo, $hostRem, $agentSandbox, $applySwitch,
# $agentHomeInBuild, $zeditor, $bash.

state=$HOME/.local/state/rem-apply
review=$state/review # the user's review checkouts (a git worktree of each repo, by its name)
log=$state/log
title="Cambios del agente"
summary_file=$state/RESUMEN.md
toplevel="nixosConfigurations.$hostName.config.system.build.toplevel"
activation="homeConfigurations.\"$user@$hostName\".activationPackage"
# Home Manager's current generation (the link its activation updates).
home_current=$HOME/.local/state/home-manager/gcroots/current-home
# The system the machine boots next: after rem-update (rem-switch-boot) it is newer than the running
# one until a reboot. Switching to it live would restart services (rem#14), so it is left as it is.
next_system=/nix/var/nix/profiles/system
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
# The repos on the host, resolved from $hostRepo and $hostRem (relative to $HOME, or absolute).
resolve_host() {
  local p=$1
  case "$p" in
    /*) ;;
    \~/*) p=$HOME/${p#\~/} ;;
    *) p=$HOME/$p ;;
  esac
  while [ "$p" != "/" ] && [ "${p%/}" != "$p" ]; do p=${p%/}; done
  printf '%s\n' "$p"
}
host_repo=$(resolve_host "$hostRepo")
host_rem=$(resolve_host "$hostRem")
repo_path() {
  case "$1" in
    nixos-config) printf '%s\n' "$host_repo" ;;
    rem) printf '%s\n' "$host_rem" ;;
  esac
}

# The repos in this run: the user's config, and rem when both have a checkout of it.
repos=(nixos-config)
if [ -e "$host_rem/.git" ] && "$agentSandbox" --build test -e "$agentHomeInBuild/rem/.git"; then
  repos+=(rem)
fi
# A run that doesn't apply leaves no `agente` branch behind (the agent could fetch it).
drop_branch() {
  local r
  for r in "${repos[@]}"; do git -C "$(repo_path "$r")" update-ref -d refs/heads/agente 2>/dev/null || true; done
}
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
  local r
  for r in "${repos[@]}"; do
    git -C "$(repo_path "$r")" worktree remove --force "$review/$r" 2>/dev/null || true
    rm -f "$state/$r.bundle"
  done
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

# Builds the system ($out) and Home Manager ($home_out) generations of the agent's commits: the
# config's, with rem's when it is in the run.
build() {
  local flake outs override=()
  local locked
  flake="git+file://$host_repo?rev=$(git -C "$host_repo" rev-parse agente)"
  if [ ${#repos[@]} = 2 ]; then
    # The agent's rem must hold the rem its config pins: building an older one would quietly undo
    # published changes.
    locked=$(git -C "$host_repo" show agente:flake.lock 2>/dev/null |
      jq -r '.nodes.rem.locked.rev // empty' || true)
    if [ -n "$locked" ] && ! git -C "$host_rem" merge-base --is-ancestor "$locked" agente 2>/dev/null; then
      fail "El rem del agente no contiene el rem que fija su flake.lock: tiene que hacer 'git pull --rebase' en ~/rem."
    fi
    override=(--override-input rem "git+file://$host_rem?rev=$(git -C "$host_rem" rev-parse agente)")
  fi
  busy "Construyendo el sistema…"
  outs=$("$agentSandbox" --build nix build --no-link --print-out-paths "${override[@]}" \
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
  local commits files kernel_old kernel_new home_old changes system apps r
  # awk, not head: head stops reading, and the next git log would die of SIGPIPE (pipefail).
  commits=$(for r in "${repos[@]}"; do git -C "$(repo_path "$r")" log --format="$r: %s" main..agente; done |
    awk 'NR <= 8' | cut -c1-100 | clean)
  files=$(for r in "${repos[@]}"; do git -C "$(repo_path "$r")" diff --name-only main agente; done)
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
    elif [ "$out" = "$(readlink -f "$next_system")" ]; then
      system="sin cambios (pendiente de reinicio)"
      echo "Sin cambios: es el sistema del próximo arranque, pendiente de reinicio."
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

for r in "${repos[@]}"; do
  # Bring the agent's last commit into the user's repo (data only, through a bundle).
  "$agentSandbox" --build \
    git -C "$agentHomeInBuild/$r" bundle create - HEAD >"$state/$r.bundle" 2>>"$log" ||
    fail "No se pudo leer el repo $r del agente."
  git -C "$(repo_path "$r")" -c transfer.fsckObjects=true fetch --quiet --no-tags --no-write-fetch-head \
    "$state/$r.bundle" +HEAD:refs/heads/agente 2>>"$log" ||
    fail "No se pudieron traer los cambios del agente en $r."
  git -C "$(repo_path "$r")" merge-base --is-ancestor main agente ||
    fail "El agente no partió de tu main actual en $r: tiene que hacer 'git pull --rebase'."

  # Review checkout: main plus the agent's changes, uncommitted, so Zed shows them as changes.
  git -C "$(repo_path "$r")" worktree remove --force "$review/$r" 2>/dev/null || true
  git -C "$(repo_path "$r")" worktree prune
  git -C "$(repo_path "$r")" worktree add --quiet --detach "$review/$r" main 2>>"$log"
  git -C "$review/$r" restore --source=agente --worktree -- .
done

build
summary ""
while true; do
  # A notification that stays until answered. No default: applying needs the click on
  # "Aplicar"; closing the notification cancels.
  choice=$(notify-send --app-name="$title" --urgency=critical --wait \
    --action=review="Editor" --action=apply="Aplicar" --action=cancel="Cancelar" \
    "$title" "$body" 2>>"$log") || choice=
  case "$choice" in
    apply)
      # Edits made in Zed become a commit on top of the agent's, then rebuild and ask again.
      edited=0
      for r in "${repos[@]}"; do
        git -C "$review/$r" add -A
        tree=$(git -C "$review/$r" write-tree)
        if [ "$tree" != "$(git -C "$(repo_path "$r")" rev-parse 'agente^{tree}')" ]; then
          edit=$(git -C "$(repo_path "$r")" commit-tree "$tree" -p agente -m "Edits made while reviewing the agent's change")
          git -C "$(repo_path "$r")" update-ref refs/heads/agente "$edit"
          edited=1
        fi
      done
      if [ "$edited" = 1 ]; then
        build
        summary "Incluye tus cambios hechos en Zed."
        continue
      fi
      break
      ;;
    review)
      # Project settings in .zed/ can make Zed run commands: then show only the diff. The list is
      # read whole first: grep -q in a pipe stops early, a writer dies of SIGPIPE and, with
      # pipefail, the check would pass.
      changed=$(for r in "${repos[@]}"; do git -C "$(repo_path "$r")" diff --name-only main agente; done)
      if grep -q '^\.zed/' <<<"$changed"; then
        for r in "${repos[@]}"; do git -C "$(repo_path "$r")" diff --src-prefix="a/$r/" --dst-prefix="b/$r/" main agente; done >"$state/cambios.diff"
        zed "$summary_file" "$state/cambios.diff"
      else
        zed "${repos[@]/#/$review/}" "$summary_file"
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
if [ "$out" != "$(readlink -f /run/current-system)" ] &&
  [ "$out" != "$(readlink -f "$next_system")" ]; then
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

echo "Applied $(for r in "${repos[@]}"; do printf '%s %s ' "$r" "$(git -C "$(repo_path "$r")" rev-parse --short agente)"; done): $out $home_out"
echo "RESULT=applied"

# main follows what is now running. A checkout only moves if it is on main.
stuck=()
for r in "${repos[@]}"; do
  p=$(repo_path "$r")
  if [ "$(git -C "$p" symbolic-ref --short -q HEAD)" != main ]; then
    git -C "$p" update-ref refs/heads/main agente
  elif ! git -C "$p" merge --ff-only --quiet agente 2>>"$log"; then
    stuck+=("$p")
  fi
done
if [ ${#stuck[@]} != 0 ]; then
  body="Aplicado, pero no pude avanzar main a 'agente' en ${stuck[*]} (¿cambios sin commitear?)." \
    notify --urgency=critical
  exit 0
fi
body=$done_msg notify --urgency=normal --expire-time=5000
