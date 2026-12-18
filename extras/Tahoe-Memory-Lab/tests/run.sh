#!/bin/bash
# Synthetic fixtures only. No application, network or privileged action.
set -eu
set -o pipefail
export LC_ALL=C
base=$(cd -P -- "$(dirname -- "$0")/.." && pwd)
cd "$base"
fail(){ printf 'FAIL %s\n' "$*" >&2;exit 1; }
ok(){ printf 'PASS %s\n' "$*"; }
b=$(mktemp -d 2>/dev/null || mktemp -d -t MemTest)
trap 'rm -f -- "$b"/a "$b"/b "$b"/p "$b"/m "$b"/w "$b"/t "$b"/mix "$b"/sample; rmdir "$b"' EXIT
for f in start.command Lean.command Restore.command lib/lean.sh lib/settings.sh;do bash -n "$f";done
bash ./start.command --help >/dev/null
for flag in '--samples 0' '--interval 61' '--samples 001' '--samples 362' '--interval -1' '--samples bad' '--samples' '--compare --focus' '--fake';do
    if bash ./start.command $flag >/dev/null 2>&1;then fail "accepted $flag";fi
done
ok 'CLI rejects invalid input'
sample(){
    cat <<EOF | awk -v num="$1" -v secs="$2" -f lib/snapshot.awk
ram:34359738368
pressure:$3
swap:total = 4096.00M used = $4 free = 1024.00M  (encrypted)
ws:150.00:50.5
Mach Virtual Memory Statistics: (page size of $5 bytes)
Pages free:                      123144.
Pages active:                     24239.
Anonymous pages:                 262144.
Pages purgeable:                   1024.
Pages stored in compressor:         9876.
Pages occupied by compressor:        256.
File-backed pages:                   512.
Pages wired down:                  131072.
Swapins:                               8.
Swapouts:                             $6.
Pageouts:                           9999.
EOF
}
sample 1 0 1 1.50G 4096 12 >"$b/a"
sample 2 60 2 1600M 4096 72 >>"$b/a"
sample 1 0 1 524288K 4096 72 >"$b/b"
sample 2 30 1 0M 4096 72 >>"$b/b"
awk -F '\t' 'NR==1 && (NF!=16 || $3!=32768 || $4!="NORMAL" || $5!=1536 || $6!=512 || $7!=1 || $8!=2 || $10!=12 || $12!=150 || $13!=50.5 || $14!=4096||$15!=1533||$16!=1020){exit 1}
    NR==2 && ($4!="WARN" || $5!=1600) {exit 1}END{if(NR!=2)exit 1}' "$b/a" || fail '4K conversion'
sample 1 0 4 2G 16384 100 | awk -F '\t' '$4!="CRITICAL"||$5!=2048||$6!=2048||$7!=4||$8!=8||$14!=16384||$15!=6132||$16!=4080{exit 1}'
awk -F '\t' 'NR==1&&$5!=512 {exit 1} NR==2&&$5!="0.00" {exit 1}' "$b/b" || fail 'swap units or zeros'
ok '4K/16K pages, swap units, physical compressor, pressure levels'
sample 1 0 unknown oops 4096 0 >"$b/w"
awk -F '\t' '$4!="UNKNOWN"||$5!="NA" {exit 1}' "$b/w"
printf 'ram:4096\nMach Virtual Memory Statistics: (page size of 4096 bytes)\nPages wired down: 1.\nPages occupied by compressor: 0.\n' |
  awk -v num=1 -v secs=0 -f lib/snapshot.awk | awk -F '\t' '$4!="UNKNOWN"||$5!="NA"||$8!="NA"||$10!="NA"||$12!="NA"||$13!="NA"||$15!="NA"||$16!="NA"{exit 1}'
if echo 'bad data'|awk -f lib/snapshot.awk >/dev/null 2>&1;then fail 'bad snapshot was accepted';fi
ok 'unknown and missing values stay distinct from zero'
awk -f lib/summary.awk "$b/a" >"$b/m"
grep -F '换出 60' "$b/m" >/dev/null
grep -F '检测到内存压力' "$b/m" >/dev/null
awk -f lib/compare.awk "$b/a" "$b/b" >"$b/t"
grep -F '60.0 → 0.0' "$b/t" >/dev/null
grep -F '1/2 → 0/2' "$b/t" >/dev/null
sample 3 120 1 0M 4096 1 >>"$b/a"
awk -f lib/summary.awk "$b/a" | grep -F '计数中断' >/dev/null
awk -f lib/compare.awk "$b/a" "$b/b" | grep -F '未知 → 0.0' >/dev/null
sample 4 180 1 0M 16384 1 >>"$b/a"
if awk -f lib/summary.awk "$b/a" >/dev/null 2>&1;then fail 'mixed page sizes';fi
if awk -f lib/compare.awk "$b/a" "$b/b" >/dev/null 2>&1;then fail 'invalid comparison';fi
ok 'counter deltas, reset handling, comparisons and mismatched samples'
cat <<'EOF' | awk -v me=501 -f lib/processes.awk >"$b/p"
 111 88   51200 5.4 /System/Library/SkyLight/WindowServer
 112 501  10240 0.0 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
 113 501  20480 0.0 /Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Helper
 114 501  12288 0.1 /Users/synthetic/SensitiveName
 115 501  500 0.2 /usr/bin/example
 116 502  99999 79.8 /private/foreign-process
 117 501  2048 85.3 /Applications/ChatGPT.app/Contents/Resources/Skydive.app/Contents/MacOS/Skydive
EOF
if grep -E 'synthetic|SensitiveName|foreign-process|/|Users' "$b/p" >/dev/null;then fail 'unexpected identity in result';fi
grep -E '^Chrome[[:space:]]30.00[[:space:]]2' "$b/p" >/dev/null
grep -E '^Other-largest[[:space:]]12.00' "$b/p" >/dev/null
grep -E '^Skydive[[:space:]]2.00' "$b/p" >/dev/null
grep -E '^WindowServer[[:space:]]50.00' "$b/p" >/dev/null
printf 'A\t1\tChrome\t50\t1\t10\nA\t2\tChrome\t120\t2\t12\nB\t1\tChrome\t10\t1\t1\n' |
    awk -v stage=A -v samples=2 -f lib/trends.awk | grep -F '+70.0' >/dev/null
ok 'classification, trend isolation, cross-user filtering and path redaction'
bash tests/lean.sh
if [ "$(uname -s)" = Darwin ];then
    /usr/bin/osascript -l JavaScript lib/apps.js list >/dev/null
    denied=$(/usr/bin/osascript -l JavaScript lib/apps.js status invalid.example)
    [ "$denied" = 'not-allowed' ] || fail 'app allowlist'
    /bin/bash start.command --once >"$b/sample"
    grep -F '物理内存' "$b/sample" >/dev/null
    /bin/bash start.command --watch --samples 2 --interval 1 >"$b/sample"
    grep -F '区间计数差' "$b/sample" >/dev/null
    if grep -E '/Users/|/Applications/|/Volumes/' "$b/sample" >/dev/null;then fail 'private path in normal output';fi
    guarded=$(/usr/bin/osascript -l JavaScript lib/apps.js invalid com.tencent.qq)
    [ "$guarded" = 'protected' ] || fail 'protected app guard'
    if grep -F '无法读取必要' "$b/sample" >/dev/null;then fail 'real counters missing';fi
    grep -F '估算使用' "$b/sample" >/dev/null || fail 'live memory estimate unavailable'
    ok 'macOS live sampler, system estimate, app guards and read-only discovery'
else
    ok 'macOS live checks skipped on this platform'
fi
