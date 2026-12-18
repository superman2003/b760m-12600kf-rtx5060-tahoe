#!/bin/bash
# All persistent-setting tests use an isolated mock or a unique throwaway test domain.
set -eu
set -o pipefail
export LC_ALL=C
base=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
cd "$base"
b=$(mktemp -d 2>/dev/null || mktemp -d -t TahoeLeanTests)
domain="org.tahoememorylab.unittest.$$"
STORE="$b/state"
mkdir "$STORE"
cleanup(){
    if [ "$(uname -s)" = Darwin ];then /usr/bin/defaults delete "$domain" >/dev/null 2>&1 || :;fi
    rm -f -- "$b"/input "$b"/state.pid "$b"/data "$b"/output "$b"/value "$b"/state/TestSetting "$b"/A.tsv "$b"/B.tsv "$b"/C.tsv "$b"/summary.txt "$b"/alert.scpt
    rmdir "$STORE" "$b" 2>/dev/null || :
}
trap cleanup EXIT
. ./lib/settings.sh
printf '8000 32000\r\n' > "$b/input"
[ "$(windows_reference "$b/input")" = 8000 ]
printf '9012 32000\n' > "$b/input"
[ "$(windows_reference "$b/input")" = 9012 ]
printf '36000 32000\n' > "$b/input"
[ -z "$(windows_reference "$b/input")" ]
printf '8000 32000\n3 4\n' > "$b/input"
[ -z "$(windows_reference "$b/input")" ]
printf '8000 32000 private\n' > "$b/input"
[ -z "$(windows_reference "$b/input")" ]
printf '%s\n' 'PASS Windows CRLF, LF and invalid baseline rejection'
if [ "$(uname -s)" != Darwin ];then
    defaults(){
        [ "$2" = "$domain" ] || return 1
        case "$1" in
            read) if [ -f "$b/value" ];then cat "$b/value";else echo 'Key does not exist' >&2;return 1;fi ;;
            read-type) printf 'Type is boolean\n';;
            delete) rm -f "$b/value";;
            write) case "$5" in true) echo 1;;false) echo 0;;*) return 1;;esac >"$b/value";;
            *) return 1;;
        esac
    }
fi
trap 'printf "FAIL lean tests at line %s\n" "$LINENO" >&2' ERR
# Supply simulated v1.1 backup records; restoration uses only the test domain.
pref_write "$domain" TestSetting 1
printf 'absent\n' >"$STORE/TestSetting"
pref undo "$domain" TestSetting 1 test >/dev/null
[ "$(pref_read "$domain" TestSetting)" = absent ]
printf '0\n' >"$STORE/TestSetting"
pref_write "$domain" TestSetting 1
pref undo "$domain" TestSetting 1 test >/dev/null
[ "$(pref_read "$domain" TestSetting)" = 0 ]
printf 'absent\n' >"$STORE/TestSetting"
pref undo "$domain" TestSetting 1 test >/dev/null
[ "$(pref_read "$domain" TestSetting)" = 0 ]
if pref desktop "$domain" TestSetting 1 test >/dev/null;then exit 1;fi
[ "$(pref_read "$domain" TestSetting)" = 0 ]
printf '%s\n' 'PASS restore-only preferences and user override'
awk -v me=501 -v state="$b/state.pid" -f lib/processes.awk >"$b/output" <<'DATA'
101 501 2048 3.3 /Applications/WeChat.app/Contents/MacOS/WeChat
203 501 2048 1.0 /Applications/QQ.app/Contents/MacOS/QQ
304 501 4096 6.0 /Applications/ChatGPT.app/Contents/MacOS/ChatGPT
401 501 2048 3.0 /Applications/QQ.app/Contents/Frameworks/QQ Helper
1011 502 2048 3.0 /Applications/QQ.app/Contents/MacOS/QQ
DATA
[ "$(cat "$b/state.pid")" = "101 203 304" ]
if grep -E '101|203|304|/Applications' "$b/output" >/dev/null;then exit 1;fi
printf '%s\n' 'PASS primary application continuity and PID redaction'
target(){
    printf '1\t0\t32768\tNORMAL\t0\t512\t512\t1000\t1\t3\t0\t90\t0\t4096\t12000\t10976\n' > "$b/data"
    printf '2\t15\t32768\t%s\t0\t512\t512\t1000\t1\t%s\t0\t90\t0\t4096\t%s\t10976\n' "$1" "$2" "$3" >> "$b/data"
    awk -v stable="$4" -f lib/target.awk "$b/data"
}
target NORMAL 3 12200 yes | grep -F '本次达标' >/dev/null
target NORMAL 3 12200 no | grep -F '不可判定' >/dev/null
target WARN 3 12200 yes | grep -F '仍需复核' >/dev/null
target NORMAL 4 12200 yes | grep -F '仍需复核' >/dev/null
target NORMAL 3 13108 yes | grep -F '本次未达到' >/dev/null
target NORMAL 3 NA yes | grep -F '跳过' >/dev/null
printf '%s\n' 'PASS 40 percent goal, interrupted sessions, pressure, swap and unknown data'

# Test the decision logic without ever sending a real system notification.
work=$b
. lib/lean.sh
fixture(){
    local tag="$1" mib="$2" health="$3" swapped="$4"
    printf '1\t0\t32768\t%s\t0\t512\t512\t1000\t1\t%s\t0\t90\t0\t4096\t%s\t10976\n' "$health" "$swapped" "$mib" > "$b/$tag.tsv"
    printf '2\t15\t32768\t%s\t0\t512\t512\t1000\t1\t%s\t0\t90\t0\t4096\t%s\t10976\n' "$health" "$swapped" "$mib" >> "$b/$tag.tsv"
}
if grep -E 'defaults[[:space:]]|(^|[[:space:]])(apps|kill|killall|purge|tuning|relieve|sudo)[[:space:]]' lib/lean.sh >/dev/null;then exit 1;fi
if grep -E '[.]hide([^a-zA-Z]|$)|[.]unhide([^a-zA-Z]|$)' lib/apps.js >/dev/null;then exit 1;fi
[ "$(grep -c 'do shell script ' lib/lean.sh)" = 1 ]
grep -F 'do shell script "/usr/bin/memory_pressure -S -l warn -s 3" with administrator privileges' lib/lean.sh >/dev/null
if [ "$(uname -s)" = Darwin ];then
    sed -n "s|^    /usr/bin/osascript -e '\(.*\)' >/dev/null$|\1|p" lib/lean.sh > "$b/input"
    grep -F 'do shell script' "$b/input" >/dev/null
    # Compile only. Never run an elevated request on a hosted test machine.
    /usr/bin/osacompile -l AppleScript -o "$b/alert.scpt" "$b/input"
    if notice_supported;then echo 'PASS simulated-mode flags available in system help'
    else echo 'System utility help did not confirm both flags; request will be disabled';fi
fi
calls=0
request_notice(){ calls=$((calls+1));return "$success"; }
pressure_read(){ printf '%s' "$pressure"; }
notice_supported(){ [ "$supported" = yes ]; }
yes(){ [ "$consent" = yes ]; }
sleep(){ :; }
attempt(){
    local rc=0
    calls=0
    tune_lean >"$b/output" || rc=$?
    [ "$calls" = "$1" ] && [ "$rc" = "$2" ] || { echo "unexpected action $calls status $rc";exit 1; }
}
pressure=1;success=0;consent=yes;supported=yes
fixture A 10000 NORMAL 0
attempt 0 1
fixture A 16000 WARN 0
attempt 0 1
fixture A 16000 CRITICAL 0
attempt 0 1
fixture A 16000 UNKNOWN 0
attempt 0 1
fixture A NA NORMAL 0
attempt 0 1
fixture A 16000 NORMAL 0
printf '3\t30\t32768\tNORMAL\t0\t512\t512\t512\t1\t12\t0\t90\t0\t4096\t16000\t10976\n' >>"$b/A.tsv"
attempt 0 1
fixture A 16000 NORMAL 0
consent=no;attempt 0 1
consent=yes;supported=no;attempt 0 1
supported=yes;pressure=4;attempt 0 1
pressure=1;success=1;attempt 1 2
success=0;attempt 1 0
echo 'PASS below target, real pressure, paging, missing data, cancellation and one-shot gate'
fixture B 11500 NORMAL 0
fixture C 12000 NORMAL 0
series(){ awk -v stable="$1" -f "lib/$2.awk" "$b/A.tsv" "$b/B.tsv" "$b/C.tsv"; }
series yes impact | grep -F 'B、C 两段均低于基线' >/dev/null
series yes target | grep -F '本次达标' >/dev/null
series no target | grep -F '不可判定' >/dev/null
fixture C 16000 NORMAL 0
series yes impact | grep -F '短暂下降' >/dev/null
series yes target | grep -F '本次未达到' >/dev/null
fixture C 12000 NORMAL 9
series yes impact | grep -F '来自换页' >/dev/null
series yes target | grep -F '不判定达标' >/dev/null
fixture C 12000 NORMAL 0
fixture B 12000 WARN 0
series yes target | grep -F '不判定达标' >/dev/null
echo 'PASS sustained and temporary changes, swap gap, unstable pressure and protected processes'

# Windows app-family baselines and macOS RSS must be treated as approximate peers.
printf 'group\tcount\tws_mib\tprivate_ws_mib\r\nWeChat\t4\t800\t300\r\nQQ\t8\t1100\t500\r\nChatGPT\t10\t1400\t710\r\nDWM\t1\t150\t60\r\n' > "$b/input"
printf 'A\t1\tWeChat\t750\t4\t0\nA\t2\tWeChat\t810\t4\t0\nA\t1\tQQ\t1500\t5\t0\nA\t2\tQQ\t1600\t6\t0\nA\t1\tWindowServer\t190\t1\t3\nA\t2\tWindowServer\t180\t1\t6\nB\t1\tQQ\t200\t1\t3\n' > "$b/output"
compare_apps(){ awk -v stage=A -v samples=2 -v stable="$1" -f lib/apps-compare.awk "$b/input" "$b/output"; }
compare_apps yes >"$b/data"
grep -E '^WeChat.*800 +300 +780 +-20' "$b/data" >/dev/null
grep -E '^QQ.*1100 +500 +1550 +\+450' "$b/data" >/dev/null
grep -E '^ChatGPT.*1400 +710 +NA +--' "$b/data" >/dev/null
grep -E '^DWM / WindowServer.*185 +--' "$b/data" >/dev/null
compare_apps no | grep -E '^QQ.*1550 +--' >/dev/null
printf 'Unexpected\t7\t42\t21\n' >> "$b/input"
compare_apps yes | grep -F '无法解析' >/dev/null
echo 'PASS Windows per-app comparisons, missing data, unstable sessions and invalid group rejection'
