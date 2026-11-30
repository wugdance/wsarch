#!/usr/bin/env bash
# Tests run against a private tmux server (-L) and a temp state dir.
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
BIN="$ROOT/bin/agent-status"
T=$(mktemp -d); export AGENT_STATUS_DIR="$T/state"; export XDG_RUNTIME_DIR="$T"
SOCKNAME="tas-test-$$"
tm() { tmux -L "$SOCKNAME" "$@"; }
cleanup() { pkill -P $$ sleep 2>/dev/null; tm kill-server 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT

pass=0 fail=0
ok()   { pass=$((pass + 1)); printf '  ok   %s\n' "$1"; }
bad()  { fail=$((fail + 1)); printf '  FAIL %s\n       %s\n' "$1" "${2:-}"; }
eq()   { [ "$2" = "$3" ] && ok "$1" || bad "$1" "expected [$3] got [$2]"; }

# Server with one session, three windows running a long "agent" (sleep), one plain shell.
tm -f /dev/null new-session -d -s main -x 120 -y 30 "exec -a claude sleep 600"
tm new-window -d -t main "exec -a pi sleep 600"
tm new-window -d -t main "exec -a codex sleep 600"
tm new-window -d -t main            # plain shell (default-command)
tm set -g default-command "exec sleep 600"
# tmux gives pane_current_command from the process name; rename via exec -a isn't visible,
# so use real sleep processes and fake "shell" detection through a bash pane below.
sleep 0.3
sleep 300 | tm -C attach -t main >/dev/null 2>&1 &      # a client, so switch-client works
sleep 0.5
CLIENT=$(tm list-clients -F '#{client_name}' | head -1)
export TMUX; TMUX="$(tm display-message -p '#{socket_path},#{pid},0')"
P1=$(tm list-panes -a -F '#{pane_id}' | sed -n 1p)
P2=$(tm list-panes -a -F '#{pane_id}' | sed -n 2p)
P3=$(tm list-panes -a -F '#{pane_id}' | sed -n 3p)
PSH=$(tm list-panes -a -F '#{pane_id}' | sed -n 4p)
as() { local pane=$1; shift; AGENT_STATUS_PANE=$pane AGENT_STATUS_FOCUSED=${FOC:-0} "$BIN" "$@"; }
summary() { tm show-option -gqv @agent_summary; }
mark()    { tm show-option -wqv -t "$1" @agent_mark; }
win()     { tm display-message -p -t "$1" '#{window_id}'; }

echo "no-op outside tmux"
out=$(env -u TMUX "$BIN" set waiting 2>&1); eq "silent no-op" "$out" ""

echo "state + bar summary"
as "$P1" set working --agent claude
case "$(summary)" in "agents: "*"● 1"*" | "*) ok "working shows titled ● 1 section";; *) bad "working shows titled ● 1 section" "$(summary)";; esac
as "$P1" set waiting --agent claude --msg "run rm?"
case "$(summary)" in *"⚠ 1"*) ok "waiting shows ⚠ 1";; *) bad "waiting shows ⚠ 1" "$(summary)";; esac
case "$(mark "$(win "$P1")")" in *"⚠"*) ok "window marked ⚠";; *) bad "window marked" "$(mark "$(win "$P1")")";; esac
as "$P2" set working --agent pi
as "$P2" set "done" --agent pi
s=$(summary); case "$s" in *"⚠ 1"*"✓ 1"*) ok "waiting then done ordering";; *) bad "summary both" "$s";; esac

echo "default state dir"
DEFDIR="/tmp/agent-status-$UID"
DEFHAD=1; [ -d "$DEFDIR" ] || DEFHAD=0
env -u AGENT_STATUS_DIR XDG_RUNTIME_DIR="$T/xdg-ignored" AGENT_STATUS_PANE=$P1 AGENT_STATUS_FOCUSED=0 "$BIN" set working --agent claude
[ -f "$DEFDIR/${SOCKNAME}_${P1#%}" ] && ok "no override: record lands in /tmp/agent-status-$UID, XDG ignored" \
  || bad "no override: record lands in /tmp/agent-status-$UID, XDG ignored" "$(ls "$DEFDIR" "$T/xdg-ignored" 2>&1)"
rm -f "$DEFDIR/${SOCKNAME}_${P1#%}" "$DEFDIR/${SOCKNAME}_${P1#%}.n"
[ "$DEFHAD" = 1 ] || rmdir "$DEFDIR" 2>/dev/null

echo "dead tmux socket (sandboxed reporter)"
DSOCK="$T/dead.sock"
out=$(TMUX="$DSOCK,$$,0" AGENT_STATUS_PANE=$P1 AGENT_STATUS_FOCUSED=1 "$BIN" set done --agent claude 2>&1); rc=$?
eq "dead socket: set exits 0" "$rc" "0"
eq "dead socket: set is silent" "$out" ""
[ -f "$AGENT_STATUS_DIR/dead.sock_${P1#%}" ] && ok "dead socket: record written" || bad "dead socket: record written" "$(ls "$AGENT_STATUS_DIR")"
rm -f "$AGENT_STATUS_DIR"/dead.sock_*
printf 'waiting\tclaude\t0\t0\tm\n' > "$AGENT_STATUS_DIR/dead.sock_424242"
out=$(TMUX="$DSOCK,$$,0" AGENT_STATUS_FOCUSED=1 "$BIN" refresh 2>&1); rc=$?
eq "unreachable pass: exit 0, silent" "$rc:$out" "0:"
[ -f "$AGENT_STATUS_DIR/dead.sock_424242" ] && ok "unreachable pass drops nothing" || bad "unreachable pass drops nothing" ""
rm -f "$AGENT_STATUS_DIR"/dead.sock_*

echo "list ordering"
first=$(as "$P1" list | head -1 | cut -f1); eq "waiting listed first" "$first" "$P1"
eq "two reported agents listed" "$(as "$P1" list | grep -vc '○')" "2"
eq "unreported agent pane discovered by name" "$(as "$P1" list | grep -c '○')" "1"
eq "discovered pane is the third one" "$(as "$P1" list | grep '○' | cut -f1)" "$P3"
case "$(summary)" in *"○ 1"*) ok "discovered agent shows ○ 1 in the bar";; *) bad "discovered agent shows ○ 1 in the bar" "$(summary)";; esac

echo "transition back to working clears"
as "$P1" set working
eq "waiting cleared when working resumes" "$(mark "$(win "$P1")")" ""
case "$(summary)" in *"⚠"*) bad "no ⚠ left" "$(summary)";; *) ok "no ⚠ left";; esac

echo "seen clears done only when focused"
FOC=0 as "$P2" seen "$P2"
case "$(summary)" in *"✓ 1"*) ok "unfocused seen keeps ✓";; *) bad "unfocused seen keeps ✓" "$(summary)";; esac
FOC=1 as "$P2" seen "$P2"
case "$(summary)" in *"✓"*) bad "focused seen clears ✓" "$(summary)";; *) ok "focused seen clears ✓";; esac

echo "done while watching leaves no record"
FOC=1 as "$P3" set working --agent codex
FOC=1 as "$P3" set "done"
eq "no record for focused done" "$(as "$P3" list | grep -vc '○')" "1"   # P1 still working

echo "renderer owns the done-while-watching rule"
F2="$AGENT_STATUS_DIR/${SOCKNAME}_${P2#%}"
printf 'done\tpi\t0\t0\tx\n' > "$F2"
FOC=1 as "$P1" refresh
[ ! -e "$F2" ] && ok "focused done discarded at render time" || bad "focused done discarded at render time" "$F2"
printf 'done\tpi\t0\t0\tx\n' > "$F2"
FOC=0 as "$P1" refresh
[ -e "$F2" ] && ok "unfocused done survives the render pass" || bad "unfocused done survives the render pass" "$F2"
as "$P2" clear

echo "gc: pane closed / agent back at shell"
as "$P3" set waiting --agent codex
tm kill-pane -t "$P3"; sleep 0.2
as "$P1" refresh
case "$(summary)" in *"⚠"*) bad "closed pane gc'd" "$(summary)";; *) ok "closed pane gc'd";; esac
tm respawn-pane -k -t "$PSH" "bash --norc -i"; sleep 0.3
as "$PSH" set waiting --agent claude
as "$PSH" refresh
eq "shell-pane record dropped" "$(as "$P1" list | cut -f1 | grep -c "^$PSH\$")" "0"

echo "wrapper shells (sh -c 'agent; ...') do not look dead"
tm respawn-pane -k -t "$P1" "sh -c 'sleep 300; true'"; sleep 0.4
eq "foreground command is a shell (the trap)" "$(tm display-message -p -t "$P1" '#{pane_current_command}')" "sh"
as "$P1" set working --agent claude
eq "record survives: agent runs under the wrapper" "$(as "$P1" list | grep -c claude)" "1"
tm respawn-pane -k -t "$P1" "exec -a claude sleep 600"; sleep 0.3; as "$P1" clear

echo "banner (tmux status line only)"
rm -f "$AGENT_STATUS_DIR"/*.n
msgs() { tm show-messages -t "$CLIENT" 2>/dev/null | grep -c 'needs you'; }
base=$(msgs)
FOC=0 as "$P1" set working --agent claude; FOC=0 as "$P1" set waiting --agent claude --msg "need ok"
eq "banner is off by default" "$(( $(msgs) - base ))" "0"
tm set -g @agent-status-banner on
FOC=0 as "$P1" set working; FOC=0 as "$P1" set waiting --msg "need ok"; sleep 0.3
eq "banner shows when an agent starts waiting" "$(( $(msgs) - base ))" "1"
tm show-messages -t "$CLIENT" | grep -q 'claude needs you · main:.*need ok' && ok "banner text: agent, place, message" || bad "banner text" "$(tm show-messages -t "$CLIENT" | tail -2)"
FOC=0 as "$P1" set working; FOC=0 as "$P1" set waiting; sleep 0.3
eq "debounced: no second banner within 10s" "$(( $(msgs) - base ))" "1"
tm set -g @agent-status-debounce 0
FOC=1 as "$P1" set working; FOC=1 as "$P1" set waiting; sleep 0.3
eq "no banner when you are looking at the pane" "$(( $(msgs) - base ))" "1"
FOC=0 as "$P1" set working; FOC=0 as "$P1" set "done"; sleep 0.3
eq "done never shows a banner" "$(( $(msgs) - base ))" "1"
tm set -gu @agent-status-banner; tm set -gu @agent-status-debounce
as "$P1" clear

echo "banner fires from the render path"
tm set -g @agent-status-banner on
FW1="$AGENT_STATUS_DIR/${SOCKNAME}_${P1#%}"
base2=$(msgs)
printf 'waiting\tclaude\t0\t0\twritten blind\n' > "$FW1"
rm -f "$FW1.n"
FOC=0 as "$P1" refresh; sleep 0.3
eq "a waiting record on an unfocused pane banners on the next pass" "$(( $(msgs) - base2 ))" "1"
tm show-messages -t "$CLIENT" | grep -q 'claude needs you · main:.*written blind' \
  && ok "render banner text: agent, place, message" || bad "render banner text" "$(tm show-messages -t "$CLIENT" | tail -2)"
FOC=0 as "$P1" refresh; sleep 0.3
eq "repeated passes announce a waiting episode at most once" "$(( $(msgs) - base2 ))" "1"
printf 'waiting\tclaude\t%s\t0\tflapped\n' "$(date +%s)" > "$FW1"
FOC=0 as "$P1" refresh; sleep 0.3
eq "a new episode right after a banner stays quiet (debounce)" "$(( $(msgs) - base2 ))" "1"
tm set -g @agent-status-debounce 0
FOC=0 as "$P1" refresh; sleep 0.3
eq "debounce 0 lets the new episode banner on the next pass" "$(( $(msgs) - base2 ))" "2"
tm set -gu @agent-status-debounce
rm -f "$FW1.n"
FOC=1 as "$P1" refresh; sleep 0.3
eq "a focused waiting record never banners" "$(( $(msgs) - base2 ))" "2"
FOC=0 as "$P1" refresh; sleep 0.3
eq "the banner waits until the pane is unfocused" "$(( $(msgs) - base2 ))" "3"
tm set -g @agent-status-banner off
FOC=0 as "$P1" refresh; sleep 0.3
eq "banner off: render pass is silent" "$(( $(msgs) - base2 ))" "3"
tm set -gu @agent-status-banner
rm -f "$FW1" "$FW1.n"
out=$(TMUX="$DSOCK,$$,0" AGENT_STATUS_PANE=$P1 AGENT_STATUS_FOCUSED=0 "$BIN" set waiting --agent claude 2>&1)
eq "dead socket: set banners nothing" "$out" ""
rm -f "$AGENT_STATUS_DIR"/dead.sock_*

echo "jump next"
as "$P1" clear; as "$P2" clear
as "$P1" set working --agent claude
as "$P2" set working --agent pi
FOC=0 as "$P2" set "done"; sleep 1
FOC=0 as "$P1" set waiting
tm select-window -t "$(win "$P2")"
"$BIN" jump next "$CLIENT" "$P2"
eq "jumps to oldest waiting" "$(tm display-message -p '#{pane_id}')" "$P1"
as "$P1" clear
tm select-window -t "$(win "$PSH")"
FOC=0 as "$P2" set "done"
"$BIN" jump next "$CLIENT" ""
eq "falls back to done" "$(tm display-message -p '#{pane_id}')" "$P2"

tm select-window -t "$(win "$P2")"
"$BIN" jump pane "$P1" '#{client_name}'
eq "unexpanded client format falls back to active client" "$(tm display-message -p -c "$CLIENT" '#{pane_id}')" "$P1"
tm select-window -t "$(win "$P2")"
"$BIN" jump pane "$P1" ""
eq "empty client falls back too" "$(tm display-message -p -c "$CLIENT" '#{pane_id}')" "$P1"

echo "fzf pick: no preview, jump on enter"
mkdir -p "$T/bin"
fakefzf() { printf '%s\n' "$1" > "$T/bin/fzf"; chmod +x "$T/bin/fzf"; }
fakefzf 'printf "%s\n" "$@" > "$FAKE_FZF_ARGS"
m=$(sed -n "s/.*j:transform(\[ -e \"\([^\"]*\)\".*/\1/p" "$FAKE_FZF_ARGS")
[ -e "$m" ] && printf exists > "$FAKE_FZF_MODE" || printf absent > "$FAKE_FZF_MODE"
head -1'
PATH="$T/bin:$PATH" FAKE_FZF_ARGS="$T/fzf.args" FAKE_FZF_MODE="$T/fzf.mode" "$BIN" pick "$CLIENT" >/dev/null 2>&1
want=$(as "$P1" list | head -1 | cut -f1)
if [ ! -f "$T/fzf.args" ]; then
  bad "pick runs fzf without preview flags" "the fake fzf was never invoked"
elif grep -q preview "$T/fzf.args"; then
  bad "pick runs fzf without preview flags" "$(cat "$T/fzf.args")"
else
  ok "pick runs fzf without preview flags"
fi
eq "enter jumps to the selected pane" "$(tm display-message -p -c "$CLIENT" '#{pane_id}')" "$want"
eq "popup opens in scroll mode (search-mode file absent at fzf start)" "$(cat "$T/fzf.mode")" "absent"
# Search is an explicit mode, not query-emptiness: {q} inside transform(...) is
# substituted shell-quoted (an empty query becomes two literal quotes) and
# FZF_QUERY-based switching leaves j/k untypable until some other key fills the
# query. The bind gates j/k and / on a mode file: / creates it, Esc clears it
# (clear-query) or aborts the popup when navigation mode is active.
if grep -q 'j:transform(\[ -e "' "$T/fzf.args" \
    && grep -q 'k:transform(\[ -e "' "$T/fzf.args" \
    && grep -q '/:transform(\[ -e "' "$T/fzf.args" \
    && grep -q 'touch "' "$T/fzf.args" \
    && grep -q 'echo clear-query' "$T/fzf.args" \
    && grep -q 'echo abort' "$T/fzf.args" \
    && ! grep -q '{q}' "$T/fzf.args"; then
  ok "j/k and / binds are gated on the mode file, esc clears or aborts"
else
  bad "j/k and / binds are gated on the mode file, esc clears or aborts" "$(cat "$T/fzf.args")"
fi
fakefzf 'exit 1'
before=$(tm display-message -p -c "$CLIENT" '#{pane_id}')
out=$(PATH="$T/bin:$PATH" "$BIN" pick "$CLIENT" 2>&1); rc=$?
eq "fzf abort (esc): silent, exit 0" "$rc:$out" "0:"
eq "fzf abort (esc): no jump" "$(tm display-message -p -c "$CLIENT" '#{pane_id}')" "$before"
rm -rf "$T/bin"

echo "popup geometry: 35% default, override wins"
mkdir -p "$T/bin"
popup_width() { # pct label
  rm -f "$T/geom" "$T/geom.ran"
  PATH="$T/bin:$PATH" "$BIN" open "$CLIENT" >/dev/null 2>&1
  if [ ! -s "$T/geom.ran" ]; then
    bad "$2" "the fake fzf never ran inside the popup (PATH did not reach it)"
  elif [ ! -s "$T/geom" ]; then
    bad "$2" "the fake fzf ran but could not read the popup geometry"
  else
    local ww pw
    read -r ww pw <"$T/geom"
    eq "$2" "$((pw + 2))" "$((ww * $1 / 100))"
  fi
}
# The fake fzf runs inside the popup pane: pane_width is the popup minus its two
# border cells, and #{popup_width} itself is only defined while tmux positions a
# popup being created, never inside one. Popups get the server's global
# environment, not the session's, so the fake-fzf dir goes on the global PATH
# for the duration; both are saved and restored. show-environment has no -v
# flag: capture with `show-environment [-g|-t main] PATH` and strip the prefix.
fakefzf "printf ran > $T/geom.ran; tmux display-message -p -t \"\${TMUX_PANE:-}\" '#{window_width} #{pane_width}' > $T/geom 2>/dev/null || tmux display-message -p '#{window_width} #{pane_width}' > $T/geom; head -1"
OLDPATH=$(tm show-environment -g PATH 2>/dev/null | cut -d= -f2-)
OLDSPATH=$(tm show-environment -t main PATH 2>/dev/null | cut -d= -f2-)
tm set-environment -g PATH "$T/bin:$PATH"
tm set-environment -t main PATH "$T/bin:$PATH"
popup_width 35 "popup defaults to 35% of the width"
tm set -g @agent-status-popup-width 50%
popup_width 50 "popup-width override wins"
tm set -gu @agent-status-popup-width
if [ -n "$OLDPATH" ]; then tm set-environment -g PATH "$OLDPATH"; else tm set-environment -gu PATH; fi
if [ -n "$OLDSPATH" ]; then tm set-environment -t main PATH "$OLDSPATH"; else tm set-environment -tu main PATH; fi
rm -rf "$T/bin" "$T/geom" "$T/geom.ran"

echo "fzf-less menu + key entry point"
as "$P1" clear; as "$P1" set working --agent claude; as "$P1" set waiting --agent claude --msg 'ok #(x)'
# A valid menu either blocks until dismissed (rc 124, tmux < 3.4) or returns 0
# after showing it (tmux >= 3.4 does not block the run-shell job); either way a
# bad command line would fail at once with output.
out=$(timeout 2 "$BIN" menu "$CLIENT" 2>&1); rc=$?
case "$rc:$out" in 124: | 0:) ok "menu is valid and shown (no fzf needed)";; *) bad "menu is valid and shown (no fzf needed)" "$rc:$out";; esac
tm send-keys -K -c "$CLIENT" Escape; sleep 0.3
out=$(AGENT_STATUS_NO_FZF=1 AGENT_STATUS_PANE=$P1 timeout 2 "$BIN" open "$CLIENT" 2>&1); rc=$?
case "$rc:$out" in 124: | 0:) ok "open falls back to the menu when fzf is missing";; *) bad "open falls back to the menu when fzf is missing" "$rc:$out";; esac
tm send-keys -K -c "$CLIENT" Escape; sleep 0.3
tm bind-key -T prefix z run-shell "true"; TMUX_PANE="" "$ROOT/agent-status.tmux"
case "$(tm list-keys -T prefix | grep ' a ')" in *"agent-status' open"*) ok "key a is bound to 'open'";; *) bad "key a is bound to open" "$(tm list-keys -T prefix | grep ' a ')";; esac
as "$P1" clear

echo "exec-wrapped agents and no client"
tm respawn-pane -k -t "$PSH" "exec -a 'bun /opt/x/node_modules/.bin/pi' sleep 600"; sleep 0.3
eq "exec-wrapped agent found by script basename" "$(as "$P1" list | grep "^$PSH" | grep -c pi)" "1"
tm respawn-pane -k -t "$PSH" "exec -a 'vim notes/pi' sleep 600"; sleep 0.3
eq "any runtime + path operand with agent basename is found" "$(as "$P1" list | grep -c "^$PSH")" "1"
tm respawn-pane -k -t "$PSH" "exec -a 'grep pi' sleep 600"; sleep 0.3
eq "bare argv word is not matched" "$(as "$P1" list | grep -c "^$PSH")" "0"
tm respawn-pane -k -t "$PSH" "bash --norc -i"; sleep 0.3
tm -L "$SOCKNAME-nc" -f /dev/null new-session -d "sleep 60"
NCT=$(tm -L "$SOCKNAME-nc" display-message -p '#{socket_path},#{pid},0')
TMUX=$NCT AGENT_STATUS_PANE=%0 "$BIN" set working; eq "set exits 0 with no attached client" "$?" "0"
tmux -L "$SOCKNAME-nc" kill-server; rm -f "$AGENT_STATUS_DIR"/*_0

echo "degrades without ps / jq"
tm respawn-pane -k -t "$PSH" "bash --norc -i"; sleep 0.3
as "$PSH" set waiting --agent claude; AGENT_STATUS_NO_PS=1 as "$PSH" refresh
eq "no ps: shell pane still dropped via foreground command" "$(as "$P1" list | cut -f1 | grep -c "^$PSH\$")" "0"
as "$P1" clear; as "$P1" set working --agent claude; AGENT_STATUS_NO_PS=1 as "$P1" refresh
eq "no ps: reported agent is kept, nothing mass-deleted" "$(as "$P1" list | grep -v '○' | grep -c claude)" "1"
as "$P1" clear
export AGENT_STATUS_PANE=$P1 AGENT_STATUS_FOCUSED=0
echo '{"notification_type":"idle_prompt","message":"m"}' | AGENT_STATUS_NO_JQ=1 "$ROOT/adapters/hook.sh" claude Notification
eq "no jq: idle_prompt is not treated as waiting" "$(as "$P1" list | grep -v '○' | grep -c claude)" "0"
echo '{"notification_type":"permission_prompt","message":"needs Bash"}' | AGENT_STATUS_NO_JQ=1 "$ROOT/adapters/hook.sh" claude Notification
eq "no jq: permission prompt is waiting, message parsed" "$(as "$P1" list | grep -c 'needs Bash')" "1"
as "$P1" clear; unset AGENT_STATUS_PANE AGENT_STATUS_FOCUSED

echo "hardening"
as "$P1" clear
as "$P1" set waiting --agent "cl\$(touch $T/pwn)aude" --msg $'esc\e[31m red\ttab #(touch '"$T"'/pwn2)'
rec=$(cat "$AGENT_STATUS_DIR"/*_"${P1#%}")
case "$rec" in *$'\e'*) bad "control chars stripped from message" "$rec";; *) ok "control chars stripped from message";; esac
name=$(cut -f2 <<<"$rec")
[[ $name =~ ^[A-Za-z0-9._-]{1,32}$ ]] && ok "agent name reduced to safe chars" || bad "agent name reduced to safe chars" "$name"
tm set -g @agent-status-banner on
as "$P1" clear; as "$P1" set working; as "$P1" set waiting --agent claude --msg 'x #(touch '"$T"'/pwn3) #{session_name}'; sleep 0.5
[ ! -e "$T/pwn3" ] && ok "tmux banner does not expand #(...) from agent text" || bad "tmux banner does not expand #(...) from agent text" "command ran"
[ ! -e "$T/pwn" ] && [ ! -e "$T/pwn2" ] && ok "no command substitution from agent name/message" || bad "no command substitution" "command ran"
tm set -gu @agent-status-banner

echo "plugin entry is idempotent"
tm set -g status-right "RIGHT"; tm set -gw window-status-format " #I:#W "
tm set -g @agent-status-key-pick "" ; tm set -g @agent-status-key-next ""
for _ in 1 2; do TMUX_PANE="" "$ROOT/agent-status.tmux"; done
eq "status-right prefixed once" "$(tm show-option -gv status-right | grep -o '@agent_summary' | wc -l)" "1"
eq "window format marked once" "$(tm show-option -gwv window-status-format | grep -o '?@agent_mark' | wc -l)" "1"
eq "hook installed once" "$(tm show-hooks -gw | grep -c '^pane-focus-in\[91\]')" "1"

echo "renderer loop: fresh bar and banner with no tmux events"
LOOPID="$AGENT_STATUS_DIR/.loop-${SOCKNAME}.pid"
tm set -g @agent-status-interval 1
TMUX_PANE="" "$ROOT/agent-status.tmux"; sleep 1
if [ -r "$LOOPID" ] && kill -0 "$(cat "$LOOPID")" 2>/dev/null; then
  ok "entry point starts a live loop (pidfile)"
else
  bad "entry point starts a live loop (pidfile)" "$(ls "$AGENT_STATUS_DIR" | grep loop || true)"
fi
LOOP1=$(cat "$LOOPID")
tm select-window -t "$(win "$PSH")"
tm set -g @agent-status-banner on
as "$P1" clear; as "$P2" clear
sleep 1.5                            # let an in-flight pass drain before the baseline
base3=$(msgs)
FW1="$AGENT_STATUS_DIR/${SOCKNAME}_${P1#%}"
printf 'working\tclaude\t0\t0\tloop\n' > "$FW1"; rm -f "$FW1.n"
sleep 2.5
case "$(summary)" in *"● 1"*) ok "loop shows working in the bar";; *) bad "loop shows working in the bar" "$(summary)";; esac
printf 'waiting\tclaude\t0\t0\tloop banner\n' > "$FW1"; rm -f "$FW1.n"
sleep 2.5
case "$(summary)" in *"⚠ 1"*) ok "bar updates within one interval, no tmux event";; *) bad "bar updates within one interval, no tmux event" "$(summary)";; esac
n=0; for _ in 1 2 3 4 5 6 7 8 9 10; do n=$(( $(msgs) - base3 )); [ "$n" -ge 1 ] && break; sleep 0.5; done
eq "banner fires from the loop pass" "$n" "1"
as "$P1" clear

echo "single instance across re-source"
tm set -g @agent-status-interval 10
TMUX_PANE="" "$ROOT/agent-status.tmux"; sleep 1
LOOP2=$(cat "$LOOPID" 2>/dev/null)
if [ -n "$LOOP2" ] && [ "$LOOP2" != "$LOOP1" ]; then ok "re-sourcing replaces the loop"; else bad "re-sourcing replaces the loop" "$LOOP1 -> $LOOP2"; fi
kill -0 "$LOOP1" 2>/dev/null && bad "old loop is gone" "pid $LOOP1 still alive" || ok "old loop is gone"
eq "exactly one loop process" "$(pgrep -fc "$BIN.{0,2}loop")" "1"

echo "interval option and default cadence"
tm set -gu @agent-status-interval
tm set -gu @agent-status-banner
kill "$(cat "$LOOPID")" 2>/dev/null; sleep 0.3
tm set -g @agent-status-interval 30
"$BIN" loop & LOOP30=$!
sleep 1                              # its first pass is done; the next one is 30s out
printf 'waiting\tclaude\t0\t0\tcadence\n' > "$FW1"; rm -f "$FW1.n"
sleep 3
case "$(summary)" in *"⚠"*) bad "interval option sets the cadence (30s: quiet for 3s)" "$(summary)";; *) ok "interval option sets the cadence (30s: quiet for 3s)";; esac
kill "$LOOP30" 2>/dev/null; wait "$LOOP30" 2>/dev/null

as "$P1" clear                       # fresh phase: default cadence, empty bar
tm set -gu @agent-status-interval    # the 30s check above left the option set
"$BIN" loop & LOOPD=$!
sleep 1.5                            # first pass done, sleeping the default 10s
printf 'waiting\tclaude\t0\t0\tdefault\n' > "$FW1"
sleep 13
case "$(summary)" in *"⚠ 1"*) ok "default interval (10s) shows fresh state";; *) bad "default interval (10s) shows fresh state" "$(summary)";; esac

echo "unchanged pass touches no tmux state"
kill "$(cat "$LOOPID")" 2>/dev/null
sleep 0.2; rm -f "$LOOPID" "$FW1" "$FW1.n"
SHIM="$T/shim"; mkdir -p "$SHIM"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s"\nexec %q "$@"\n' "$T/tmux.log" "$(command -v tmux)" > "$SHIM/tmux"
chmod +x "$SHIM/tmux"
as "$P1" clear
PATH="$SHIM:$PATH" as "$P1" refresh
: > "$T/tmux.log"
PATH="$SHIM:$PATH" as "$P1" refresh
eq "unchanged pass: no tmux writes, no redraw" "$(grep -Ec 'set-option|refresh-client' "$T/tmux.log")" "0"
printf 'waiting\tclaude\t0\t0\tshim\n' > "$FW1"
: > "$T/tmux.log"
PATH="$SHIM:$PATH" as "$P1" refresh
eq "changed pass: one write batch" "$(grep -c '^set-option' "$T/tmux.log")" "1"
eq "changed pass: redraws once" "$(grep -c 'refresh-client' "$T/tmux.log")" "1"
: > "$T/tmux.log"
printf 'working\tclaude\t0\t0\tshim\n' > "$FW1"
PATH="$SHIM:$PATH" as "$P1" refresh
eq "transition to working: redraws and clears the mark" "$(grep -c 'refresh-client' "$T/tmux.log")" "1"
rm -f "$FW1"

echo "loop dies with the tmux server"
tm -L "$SOCKNAME-orp" -f /dev/null new-session -d "sleep 60"
NCT=$(tmux -L "$SOCKNAME-orp" display-message -p '#{socket_path},#{pid},0')
tmux -L "$SOCKNAME-orp" set -g @agent-status-interval 1
TMUX=$NCT TMUX_PANE="" "$ROOT/agent-status.tmux"; sleep 1
ORP="$AGENT_STATUS_DIR/.loop-$SOCKNAME-orp.pid"
if [ -r "$ORP" ]; then
  ORPPID=$(cat "$ORP")
  tmux -L "$SOCKNAME-orp" kill-server; sleep 2
  kill -0 "$ORPPID" 2>/dev/null && bad "loop dies with the tmux server" "orphaned pid $ORPPID" || ok "loop dies with the tmux server"
else
  bad "loop dies with the tmux server" "no pidfile for the orphan-server loop"
fi
tm -L "$SOCKNAME-orp" kill-server 2>/dev/null
rm -f "$ORP"

echo "opencode adapter contract (node)"
if node_out=$(node "$ROOT/tests/opencode-adapter.test.mjs" 2>&1); then
  ok "adapter contract pinned"
else
  bad "adapter contract pinned" "$node_out"
fi

echo "installer: opencode plugins dir"
IH="$T/home"; RP="$T/redirected/plugins"
DEF="$IH/.config/opencode/plugins/tmux-agent-status.js"
OVR="$RP/tmux-agent-status.js"
HOME="$IH" bash "$ROOT/install.sh" opencode >/dev/null
eq "no override: linked into the documented plugins dir" "$(readlink "$DEF")" "$ROOT/adapters/opencode/tmux-agent-status.js"
HOME="$IH" OPENCODE_PLUGIN_DIR="$RP" bash "$ROOT/install.sh" opencode >/dev/null
eq "override: linked into the redirected plugins dir" "$(readlink "$OVR")" "$ROOT/adapters/opencode/tmux-agent-status.js"
[ -L "$DEF" ] && ok "override leaves the default install alone" || bad "override leaves the default install alone" "default link missing"
HOME="$IH" OPENCODE_PLUGIN_DIR="$RP" bash "$ROOT/install.sh" opencode --uninstall >/dev/null
[ ! -L "$OVR" ] && ok "uninstall removes the redirected link" || bad "uninstall removes the redirected link" "$OVR"
HOME="$IH" bash "$ROOT/install.sh" opencode --uninstall >/dev/null
[ ! -L "$DEF" ] && ok "uninstall removes the default link" || bad "uninstall removes the default link" "$DEF"

echo; echo "passed $pass, failed $fail"
[ "$fail" = 0 ]
