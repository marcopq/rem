# shellcheck shell=bash
# agent-guard: PreToolUse hook for the agents' Bash tool, packaged in os/agents.nix.
# Reads the hook JSON on stdin. Exit 0 allows the command; exit 2 blocks it and stderr is shown
# to the agent. Every other failure also ends in exit 2 (fail closed). stdout stays empty.
# Plain text matching: a safety net against mistakes, not a security boundary.

exec >/dev/null
# Byte-wise string handling everywhere; the rules only match ASCII.
export LC_ALL=C
# Whatever fails unexpectedly (errexit, nounset) blocks instead of passing an odd exit code.
trap 'rc=$?; if [ "$rc" -ne 0 ] && [ "$rc" -ne 2 ]; then
  echo "agent-guard: internal error ($rc), blocked." >&2
  exit 2
fi' EXIT

# Appends one line per blocked command: time, rule, cwd, command. Never affects the decision.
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
  echo "agent-guard: blocked ($1). If the match is only data (a note, a file, a search pattern), use the Write/Edit/Read/Grep tools instead of the shell. Otherwise ask the user to run it themselves." >&2
  log_block "$1" 2>/dev/null || true
  exit 2
}

input=$(cat) || block "unreadable hook input"
jq -se 'length == 1' <<<"$input" >/dev/null 2>&1 || block "invalid hook input"
cmd=$(jq -r '.tool_input?.command? // empty | if type == "string" then . else tojson end' \
  <<<"$input" 2>/dev/null) || block "invalid hook input"
[ -n "$cmd" ] || exit 0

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
has '(^|[[:space:];&|])rm[[:space:]]+(-[[:alnum:]-]*[[:space:]]+)*(/|~|\$HOME|/home(/marco)?|/mnt(/[^[:space:]/]+)?|/nix|/etc|/boot)/?\*?([[:space:]]|$)' &&
  block "rm on a top-level path"
has 'btrfs[[:space:]]+(subvolume|subvol|sub)[[:space:]]+(delete|del)|btrfs[[:space:]]+(rescue|device[[:space:]]+(add|remove|delete))|btrfs[[:space:]]+check[[:space:]].*--repair' &&
  block "destructive btrfs"
# Force, mirror or delete push, also as a combined short flag (-fu) or refspec (+main, :branch).
has 'git([[:space:]]+-[cC][[:space:]]+[^[:space:]]+)*[[:space:]]+push([[:space:]].*)?[[:space:]](--force|--force-with-lease|--mirror|--delete|-[[:alnum:]]*[fd][[:alnum:]]*)([^[:alnum:]_-]|$)|git[[:space:]].*push[[:space:]].*[[:space:]][+:][^[:space:]]' &&
  block "force or delete push"
has 'gh[[:space:]]+(repo[[:space:]]+(delete|archive|rename)|api[[:space:]].*(-X|--method)[[:space:]=]*DELETE|auth[[:space:]]+(token|logout))' &&
  block "dangerous gh command"
has 'gh[[:space:]]+auth[[:space:]]+status([[:space:]].*)?[[:space:]](--show-token|-[[:alpha:]]*t)' &&
  block "dangerous gh command"
# The keyring (gnome-keyring): its CLI, its D-Bus names (so busctl/gdbus/dbus-send/scripts are
# caught too) and its files. gh and git still reach it internally.
has 'secret-tool|org\.freedesktop\.secrets|org\.freedesktop\.Secret|keyrings/[^[:space:]]*\.keyring' &&
  block "secret store"
exit 0
