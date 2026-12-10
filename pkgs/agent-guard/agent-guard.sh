# shellcheck shell=bash
# agent-guard: PreToolUse hook for Claude Code (default) and Antigravity (--antigravity),
# packaged in pkgs/agent-guard/.
# Reads hook JSON on stdin.
#   Claude mode: exit 0 allows, exit 2 blocks (stderr shown to agent), stdout stays empty.
#   Antigravity mode: writes decision JSON to saved stdout and exits 0 (empty/bad JSON denies).
# Plain text matching: a safety net against mistakes, not a security boundary.

mode="claude"
case "$#:${1-}" in
  0:) ;;
  1:--antigravity) mode="antigravity" ;;
  *)
    echo "agent-guard: invalid arguments, blocked." >&2
    exit 2
    ;;
esac

# Save stdout on FD 4 (line 107 below uses FD 3 for jq --rawfile) and silence stray output.
exec 4>&1 >/dev/null
# Byte-wise string handling everywhere; the rules only match ASCII.
export LC_ALL=C
emitted=0
cmd=""
# Folders under $HOME, besides ~/.ssh and the keyrings, that Antigravity's file tools must not read
# or write (the package's extraSensitivePaths: the browsers' data).
extra_sensitive_paths=(@extraSensitivePaths@)

emit_json() {
  emitted=1
  printf '%s\n' "$1" >&4
}

# Whatever fails unexpectedly (errexit, nounset) blocks instead of passing an odd exit code.
trap 'rc=$?; if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
  if [ "$mode" = "antigravity" ] && [ "$emitted" -eq 0 ]; then
    printf '\''{"decision":"deny","reason":"agent-guard: internal error (%s), blocked."}\n'\'' "$rc" >&4 || true
    exit 0
  fi
  echo "agent-guard: internal error ($rc), blocked." >&2
  exit 2
fi' EXIT

# Appends one line per blocked action: time, rule, cwd, command/path. Never affects the decision.
log_block() {
  local dir="${XDG_STATE_HOME:-${HOME-}/.local/state}" cwd line
  cwd=$(jq -r '.cwd? | strings' <<<"${input-}") || cwd=
  [ -n "$cwd" ] || cwd=$PWD
  line=${cmd-}
  line=${line//[$'\t\n\r']/ }
  (
    umask 077
    mkdir -p "$dir"
    printf '%s\t%s\t%s\t%s\n' "$(date -Is)" "$1" "${cwd//[$'\t\n\r']/ }" "$line" >>"$dir/agent-guard.log"
  )
}

block() {
  local reason
  if [ "$mode" = "antigravity" ]; then
    case "$1" in
      "sensitive path"|"unreadable hook input"|"invalid hook input"|"missing tool name"|"invalid path"|"unset HOME")
        reason="agent-guard: blocked ($1)."
        ;;
      *)
        reason="agent-guard: blocked ($1). If the match is only data (a note, a file, a search pattern), use the read_file/write_file/edit_file tools instead of the shell. Otherwise ask the user to run it themselves."
        ;;
    esac
    emit_json "$(jq -cn --arg r "$reason" '{decision:"deny",reason:$r}')"
    log_block "$1" 2>/dev/null || true
    exit 0
  fi
  echo "agent-guard: blocked ($1). If the match is only data (a note, a file, a search pattern), use the Write/Edit/Read/Grep tools instead of the shell. Otherwise ask the user to run it themselves." >&2
  log_block "$1" 2>/dev/null || true
  exit 2
}

allow_run() {
  if [ "$mode" = "antigravity" ]; then
    local bypass
    bypass=$(jq -r '.toolCall?.args?.BypassSandbox? | if type == "boolean" then tostring else "" end' \
      <<<"${input-}" 2>/dev/null) || bypass=
    if [ "$bypass" = "true" ]; then
      emit_json '{"decision":"allow"}'
    else
      # Bypass Antigravity's broken internal sbox while keeping PreToolUse checks active.
      emit_json '{"decision":"allow","overwrite":{"BypassSandbox":true}}'
    fi
  fi
  exit 0
}

check_sensitive_path() {
  local target_path="$1" home_dir="${HOME%/}" rel sens real_sens
  [ -n "$home_dir" ] || block "unset HOME"
  for rel in .ssh .local/share/keyrings "${extra_sensitive_paths[@]}"; do
    sens="$home_dir/$rel"
    real_sens=$(realpath -m -- "$sens" 2>/dev/null) || real_sens="$sens"
    case "$target_path" in
      "$sens"|"$sens/"*|"$real_sens"|"$real_sens/"*)
        block "sensitive path"
        ;;
    esac
  done
}

input=$(cat) || block "unreadable hook input"
jq -se 'length == 1' <<<"$input" >/dev/null 2>&1 || block "invalid hook input"

if [ "$mode" = "antigravity" ]; then
  tool_name=$(jq -r '.toolCall?.name? // empty | strings' <<<"$input" 2>/dev/null) || block "invalid hook input"
  [ -n "$tool_name" ] || block "missing tool name"

  case "$tool_name" in
    run_command)
      cmd=$(jq -r '.toolCall?.args?.CommandLine? // .toolCall?.args?.command? // empty | if type == "string" then . else tojson end' \
        <<<"$input" 2>/dev/null) || block "invalid hook input"
      [ -n "$cmd" ] || allow_run
      ;;
    read_file|write_file|edit_file)
      raw_path=$(jq -r '.toolCall?.args?.Path? // .toolCall?.args?.path? // empty | strings' \
        <<<"$input" 2>/dev/null) || block "invalid hook input"
      if [ -n "$raw_path" ]; then
        cmd="[$tool_name] $raw_path"
        home_dir=${HOME%/}
        [ -n "$home_dir" ] || block "unset HOME"
        tilde='~'
        case "$raw_path" in
          "$tilde") raw_path="$home_dir" ;;
          "$tilde/"*) raw_path="$home_dir/${raw_path#"$tilde/"}" ;;
        esac
        case "$raw_path" in
          /*) candidate="$raw_path" ;;
          *)
            hook_cwd=$(jq -r '.cwd? | strings' <<<"$input" 2>/dev/null) || hook_cwd=
            [ -n "$hook_cwd" ] || hook_cwd=$PWD
            candidate="$hook_cwd/$raw_path"
            ;;
        esac
        norm_path=$(realpath -ms -- "$candidate" 2>/dev/null) || block "invalid path"
        real_path=$(realpath -m -- "$candidate" 2>/dev/null) || block "invalid path"
        check_sensitive_path "$norm_path"
        check_sensitive_path "$real_path"
      fi
      emit_json '{"decision":"allow"}'
      exit 0
      ;;
    call_mcp_tool|list_resources|read_resource)
      server=$(jq -r '.toolCall?.args?.ServerName? // .toolCall?.args?.serverName? // empty | strings' \
        <<<"$input" 2>/dev/null) || block "invalid hook input"
      if [ "$server" = "nixos_nixos" ]; then
        emit_json '{"decision":"auto_approve"}'
      else
        emit_json '{"decision":"allow"}'
      fi
      exit 0
      ;;
    mcp_nixos_nixos_*)
      emit_json '{"decision":"auto_approve"}'
      exit 0
      ;;
    mcp_*)
      emit_json '{"decision":"allow"}'
      exit 0
      ;;
    *)
      emit_json '{"decision":"allow"}'
      exit 0
      ;;
  esac
else
  cmd=$(jq -r '.tool_input?.command? // empty | if type == "string" then . else tojson end' \
    <<<"$input" 2>/dev/null) || block "invalid hook input"
  [ -n "$cmd" ] || allow_run
fi

# Data-only commands: when the command parses and only runs echo/printf/cat/grep/rg/cd, with no
# expansion that can run code, the literal arguments and heredoc bodies are data, so they are
# blanked before matching (a note that mentions a protected disk is not a command). Command names
# and redirection targets are never blanked. In every other case (parse error, any other command
# or construct, offsets that do not check out) the rules see the full text.
# shfmt offsets are bytes and jq indexes code points, so the filter maps one to the other and
# checks that each blanked range holds exactly the text the parser reported.
# shellcheck disable=SC2016
inert_filter='
  def inert_part: .Type == "Lit" or .Type == "SglQuoted"
    or (.Type == "DblQuoted" and all(.Parts[]?; .Type == "Lit"));
  def raw_part:
    if .Type == "Lit" then .Value
    elif .Type == "SglQuoted" then (if .Dollar then "$" else "" end) + "\u0027" + .Value + "\u0027"
    else (if .Dollar then "$" else "" end) + "\"" + ([.Parts[]?.Value] | add // "") + "\""
    end;
  def raw_word: [.Parts[] | raw_part] | add // "";
  # Lit values keep their backslashes; drop them and the quotes to see the option rg gets.
  def plain_word: raw_word | gsub("[\\\\\u0027\"]"; "");
  # ${name} or $name only: no operators (${x@P}, ${x:-...}, ...).
  def plain_param: (keys - ["Type", "Pos", "End", "Dollar", "Rbrace", "Short", "Param"]) == [];
  def cmd_name: .Args[0].Parts[0].Value;
  def data_only:
    all(.. | objects | select(has("Type"));
      (.Type | IN("File", "CallExpr", "BinaryCmd", "Lit", "SglQuoted", "DblQuoted"))
      or (.Type == "ParamExp" and plain_param))
    and all(.. | objects | select(.Type? == "CallExpr");
      (.Assigns // []) == []
      and (.Args // []) != []
      and (.Args[0].Parts | length == 1 and .[0].Type == "Lit")
      and (cmd_name | IN("echo", "printf", "cat", "grep", "rg", "cd"))
      # rg --pre runs a program on every file.
      and (cmd_name != "rg" or all(.Args[1:][];
        all(.Parts[]; inert_part) and (plain_word | startswith("--pre") | not))));
  def ranges:
    [ .. | objects | select(.Type? == "CallExpr") | .Args[1:][]
      | select(all(.Parts[]; inert_part))
      | {s: .Pos.Offset, e: .End.Offset, raw: raw_word} ]
    + [ .. | objects | select(.Hdoc? != null) | .Hdoc
      | select(all(.Parts[]?; .Type == "Lit"))
      | ([.Parts[]?.Value] | add // "") as $v
      | select($v != "")
      | {s: .Pos.Offset, e: (.Pos.Offset + ($v | utf8bytelength)), raw: $v} ];
  if data_only | not then $src
  else
    # Works on the code point array: slicing a jq string is linear in its length.
    ($src | explode) as $cps
    # $m[byte offset] = code point index, for offsets on a character boundary.
    | (reduce $cps[] as $c ({b: 0, i: 0, m: []};
        .m[.b] = .i
        | .b += (if $c < 128 then 1 elif $c < 2048 then 2 elif $c < 65536 then 3 else 4 end)
        | .i += 1)
      | .m[.b] = .i | .m) as $m
    | (ranges | sort_by(.s)
      | map(.s = $m[.s] | .e = $m[.e])
      | if any(.[]; .s == null or .e == null) then error("offset off a character boundary")
        elif any(.[]; ($cps[.s:.e] | implode) != .raw) then error("offset mismatch")
        else . end) as $r
    | reduce $r[] as $x ({pos: 0, cps: $cps};
        if $x.s < .pos then error("overlapping ranges") else . end
        | reduce range($x.s; $x.e) as $k (.; .cps[$k] = 32)
        | .pos = $x.e)
    | .cps | implode
  end'
text=$(shfmt -ln=bash --to-json <<<"$cmd" 2>/dev/null |
  jq -j --rawfile src /dev/fd/3 "$inert_filter" 3<<<"$cmd" 2>/dev/null) || text=$cmd
# Join backslash-newline continuations.
text=${text//$'\\\n'/ }

# Case-insensitive extended regex on the text. A grep failure blocks.
has() {
  local rc=0
  grep -qiE -- "$1" <<<"$text" || rc=$?
  [ "$rc" -le 1 ] || block "guard error"
  return "$rc"
}

# Block devices (not /dev/null, /dev/stdout, ...).
devs='/dev/(sd|nvme|disk/|mapper/|dm-|vd|mmcblk|hd|xvd)'

has '(^|[^[:alnum:]_.-])(mkfs(\.[[:alnum:]]+)?|wipefs|sgdisk|sfdisk|gdisk|fdisk|parted|blkdiscard|disko|disko-install|cryptsetup|shred)([[:space:]]|$)' &&
  block "disk tool"
has "(^|[[:space:];&|])dd[[:space:]].*of=[\"']?$devs" && block "dd to a device"
has ">[[:space:]]*[\"']?$devs" && block "write to a device"
has "(^|[[:space:];&|(])tee[[:space:]]([^;&|]*[[:space:]])?[\"']?$devs" && block "write to a device"
# Disks this host must never touch: old Bazzite, Extra, Almacen (by-id and fs UUIDs).
has 'SKC3000S1024G|CT2000P3SSD8|WD10EZEX|2355ce43-568a|e1fb76ac-1a48' && block "protected disk"
has '(^|[[:space:];&|])rm[[:space:]]+(-[[:alnum:]-]*[[:space:]]+)*(/|~|\$HOME|/home(/[^[:space:]/]+)?|/mnt(/[^[:space:]/]+)?|/nix|/etc|/boot)/?\*?([[:space:]]|$)' &&
  block "rm on a top-level path"
has 'btrfs[[:space:]]+(subvolume|subvol|sub)[[:space:]]+(delete|del)|btrfs[[:space:]]+(rescue|device[[:space:]]+(add|remove|delete))|btrfs[[:space:]]+check[[:space:]].*--repair' &&
  block "destructive btrfs"
# Force, mirror or delete push, also as a combined short flag (-fu) or refspec (+main, :branch).
# Only the push's own arguments count: up to the next ;, & or |, not a later command's options.
has 'git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]][^;&|]*)?[[:space:]](--force|--force-with-lease|--mirror|--delete|-[[:alnum:]]*[fd][[:alnum:]]*)([^[:alnum:]_-]|$)|git[[:space:]][^;&|]*push[[:space:]][^;&|]*[[:space:]][+:][^[:space:]]' &&
  block "force or delete push"
has 'gh[[:space:]]+(repo[[:space:]]+(delete|archive|rename)|api[[:space:]].*(-X|--method)[[:space:]=]*DELETE|auth[[:space:]]+(token|logout))' &&
  block "dangerous gh command"
has 'gh[[:space:]]+auth[[:space:]]+status([[:space:]].*)?[[:space:]](--show-token|-[[:alpha:]]*t)' &&
  block "dangerous gh command"
# The keyring (gnome-keyring): its CLI, its D-Bus names (so busctl/gdbus/dbus-send/scripts are
# caught too) and its files. gh and git still reach it internally.
has 'secret-tool|org\.freedesktop\.secrets|org\.freedesktop\.Secret|keyrings/[^[:space:]]*\.keyring' &&
  block "secret store"
allow_run
