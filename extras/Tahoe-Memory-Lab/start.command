#!/bin/bash
# Runs on the Bash supplied with macOS (3.2+).
set -o pipefail
set -u
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH LC_ALL=C
umask 077
HERE="$(CDPATH='' cd -P -- "$(dirname -- "$0")" && pwd)" || exit 1
LIB="$HERE/lib"
mode=menu
stable=yes
first_protected=""
win=""
interval=5
samples=13
save=no
selected=""
usage(){
    cat <<'HELP'
Tahoe Memory Lab
  /bin/bash start.command                   交互菜单
  /bin/bash start.command --lean            只尝试一次缓存回收，保持窗口及特效
  /bin/bash start.command --undo            还原 v1.1 留存的旧偏好备份
  /bin/bash start.command --once            单次只读检查
  /bin/bash start.command --watch           持续采样，默认 13 次，每 5 秒一次
  /bin/bash start.command --focus           逐项确认退出应用，然后复测
  /bin/bash start.command --compare         手动改变一项负载，比较前后两段
选项  --samples 2..361  --interval 1..60  --save
--save 将分类统计和摘要保存到桌面新目录。默认不保留采样文件。
HELP
}
fail(){ printf '停止：%s\n' "$1" >&2; exit 2; }
while [ "$#" -gt 0 ]; do
    case "$1" in
        --once|--watch|--focus|--compare|--lean|--undo)
            [ "$mode" = menu ] || fail '一次只能选择一种模式。'
            mode=$(printf '%s' "$1" | cut -c3-) ;;
        --save) save=yes ;;
        --samples|--interval)
            [ "$#" -ge 2 ] || fail '缺少数值。'
            case "$2" in ''|*[!0-9]*|0*|????*) fail '请输入范围内的正整数。';; esac
            if [ "$1" = --samples ]; then
                [ "$2" -ge 2 ] && [ "$2" -le 361 ] || fail '采样次数应在 2 至 361 之间。'
                samples=$2
            else
                [ "$2" -le 60 ] || fail '间隔应为 1 至 60 秒。'
                interval=$2
            fi
            shift ;;
        --help|-h) usage; exit 0 ;;
        *) usage >&2; exit 2 ;;
    esac
    shift
done
[ "$(uname -s)" = Darwin ] || fail '请在 macOS 中运行。Windows 和 Linux 仅运行解析器测试。'
[ "$(id -u)" != 0 ] || fail '请用已登录的普通用户运行，不要使用 sudo。'
for f in snapshot.awk processes.awk summary.awk compare.awk trends.awk apps.js settings.sh lean.sh target.awk impact.awk apps-compare.awk; do
    [ -r "$LIB/$f" ] || fail '找不到同目录内的 lib 文件，请解压完整发行包。'
done
banner(){
    printf '\n%s\n' 'Tahoe Memory Lab  |  内存压力与卡顿排查'
    printf '%s\n' '监测无需授权。一次性缓存提示需要本机确认。默认不保存、不上传。'
}
interact(){ [ -t 0 ] && [ -t 1 ] || fail '此模式需要本机交互终端。'; }
yes(){
    local ans
    printf '%s [y/N] ' "$1"
    IFS= read -r ans || return 1
    case "$ans" in y|Y|yes|YES) return 0;; *) return 1;; esac
}
banner
. "$LIB/settings.sh"
. "$LIB/lean.sh"
if [ "$mode" = menu ];then
    interact
    printf '%s\n' '1   观察约一分钟（建议在卡顿时选）' '2   选择应用减负并对比' '3   比较两种工作状态' '4   快速看一眼' '5   观察约五分钟并把脱敏报告存到桌面' '6   只尝试回收内存，保留窗口与特效' '7   仅恢复 v1.1 的旧设置' '0   退出'
    printf '选择 [1] '
    IFS= read -r ans || exit 0
    case "$ans" in
        ''|1) mode=watch ;;
        2) mode=focus;samples=4;interval=3;;
        3) mode=compare;samples=7;interval=5;;
        4) mode=once;;
        5) mode=watch;samples=31;interval=10;save=yes;;
        6) mode=lean;samples=7;interval=5;;
        7) mode=undo;;
        0) exit 0;;
        *) fail '选项无效。';;
    esac
    if [ "$mode" != undo ] && [ "$save" = no ] && yes '把本次报告存到桌面？'; then save=yes;fi
fi
case "$mode" in
    once) samples=1 ;;
    focus|compare|lean) interact ;;
    undo) interact; tuning undo; exit $? ;;
esac
win=$(windows_reference "$HERE/private/windows-mib") || win=
work=$(mktemp -d -t TahoeMemoryLab) || fail '无法创建临时工作目录。'
[ -d "$work" ] && [ -n "$work" ] || fail '无可用工作目录。'
cleanup(){
    local part
    for part in A.tsv B.tsv C.tsv last.tsv processes.tsv summary.txt current.txt state.pid; do
        rm -f -- "$work/$part"
    done
    rmdir "$work" 2>/dev/null || :
}
trap cleanup EXIT
trap 'exit 130' INT TERM HUP
me=$(id -u)
printf 'stage\tsample\tcategory\trss_mib\tprocess_count\tcpu_pct\n' >"$work/processes.tsv"
printf 'Tahoe Memory Lab    %s    %s\n' "$(sw_vers -productVersion)" "$(uname -m)" >"$work/summary.txt"
take(){
    local i="$1" elapsed="$2" tag="$3" pressure ram swap
    ram=$(sysctl -n hw.memsize 2>/dev/null) || return 1
    pressure=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null) || pressure=unknown
    swap=$(sysctl -n vm.swapusage 2>/dev/null) || swap=
    : >"$work/state.pid"
    if ! ps -Aww -o pid=,uid=,rss=,pcpu=,comm= 2>/dev/null |
        awk -v state="$work/state.pid" -v me="$me" -f "$LIB/processes.awk" | sort -t $'\t' -k2,2nr >"$work/last.tsv";then
        : >"$work/last.tsv"
    fi
    local ids
    ids=$(cat "$work/state.pid")
    if [[ ! "$ids" =~ ^[1-9][0-9]*[[:space:]][1-9][0-9]*[[:space:]][1-9][0-9]*$ ]];then stable=no;fi
    if [ -z "$first_protected" ];then first_protected=$ids;elif [ "$ids" != "$first_protected" ];then stable=no;fi
    awk -v s="$tag" -v i="$i" '{print s "\t" i "\t" $0}' "$work/last.tsv" >>"$work/processes.tsv" || return 1
    {
        printf 'ram:%s\npressure:%s\nswap:%s\n' "$ram" "$pressure" "$swap"
        awk '$1=="WindowServer" { print "ws:" $2 ":" $4 }' "$work/last.tsv"
        vm_stat
    } | awk -v num="$i" -v secs="$elapsed" -f "$LIB/snapshot.awk"
}
capture(){
    local tag="$1" i=1 t0="$SECONDS" file="$work/$1.tsv" elapsed
    printf 'sample\tseconds\tram_mib\tpressure\tswap_used_mib\twired_mib\tcompressor_mib\tfile_backed_mib\tswapins\tswapouts\tpageouts\twindowserver_rss_mib\twindowserver_cpu_pct\tpage_bytes\tused_est_mib\tapp_est_mib\n' >"$file"
    printf '\n%s 段    %d 次，间隔 %d 秒\n' "$tag" "$samples" "$interval"
    while [ "$i" -le "$samples" ];do
        elapsed=$((SECONDS-t0))
        take "$i" "$elapsed" "$tag" >"$work/current.txt" || fail '系统未返回有效数据，未输出估计数。'
        cat "$work/current.txt" >>"$file" || fail '写入采样失败。'
        awk -F '\t' -v total="$samples" '{ printf "%3d/%d   %-8s    交换 %s    联动 %s    压缩器 %s MiB\n",$1,total,$4,$5,$6,$7 }' "$work/current.txt"
        i=$((i+1))
        if [ "$i" -le "$samples" ];then sleep "$interval"; fi
    done
    printf '\n%s 段\n' "$tag" >>"$work/summary.txt"
    awk -v win="$win" -f "$LIB/summary.awk" "$file" | tee -a "$work/summary.txt" || fail '采样缺失，不能生成摘要。'
    if [ -s "$work/last.tsv" ];then
        {
            printf '\n%-19s  %s   %s   %s\n' '最后一次的分类' 'RSS MiB' '进程数' 'CPU %'
            awk -F '\t' '{printf "%-19s  %9.1f  %4d     %6.1f\n",$1,$2,$3,$4}' "$work/last.tsv"
            printf '%s\n' 'RSS 含共享页，不要相加当作整机用量。Other-largest 是本用户未分类进程中最大的一项。'
            awk -v stage="$tag" -v samples="$samples" -f "$LIB/trends.awk" "$work/processes.tsv"
            if [ -f "$HERE/private/windows-apps.tsv" ] && [ ! -L "$HERE/private/windows-apps.tsv" ];then
                awk -v stage="$tag" -v samples="$samples" -v stable="$stable" -f "$LIB/apps-compare.awk" "$HERE/private/windows-apps.tsv" "$work/processes.tsv"
            fi
        } | tee -a "$work/summary.txt"
    else
        printf '%s\n' '未获得进程统计，系统内存采样仍可用。' | tee -a "$work/summary.txt"
    fi
}
app_label(){
    case "$1" in
        com.apple.Safari) printf 'Safari';;
        com.google.Chrome) printf 'Chrome';;
        com.microsoft.edgemac) printf 'Edge';;
        org.mozilla.firefox) printf 'Firefox';;
        com.tinyspeck.slackmacgap) printf 'Slack';;
        com.hnc.Discord) printf 'Discord';;
        com.spotify.client) printf 'Spotify';;
        *) return 1;;
    esac
}
apps(){ /usr/bin/osascript -l JavaScript "$LIB/apps.js" "$@" 2>/dev/null; }
relieve(){
    local list app name request state round
    printf '\n%s\n' '只选择此时可以退出、已经保存工作的应用。请先确认没有通话或下载。拒绝或按回车即可跳过。'
    list=$(apps list) || { printf '%s\n' '无法查询应用。请手动退出不需要的应用，然后复测。';return; }
    if [ -z "$list" ];then printf '%s\n' '没有识别到可选的应用。可手动减少标签页，或保持现状做对照。';return;fi
    for app in $list;do
        name=$(app_label "$app") || continue
        yes "正常退出 $name？" || continue
        request=$(apps quit "$app") || request=unavailable
        if [ "$request" != requested ];then
            printf '没有退出 %s。可切回终端重试或手动操作。\n' "$name"
            continue
        fi
        state=running; round=0
        while [ "$state" = running ] && [ "$round" -lt 6 ];do
            sleep 1; state=$(apps status "$app") || state=unknown
            round=$((round+1))
        done
        if [ "$state" = absent ];then
            printf '%s 已退出。\n' "$name"
            selected="$selected $app"
        else
            printf '%s 尚未确认退出，请检查是否有保存提示。不会强制结束。\n' "$name"
        fi
    done
}
save_report(){
    local dst part
    [ "$save" = yes ] || return 0
    if [ ! -d "$HOME/Desktop" ];then printf '%s\n' '没有可访问的桌面目录，结果仅在终端显示。' >&2;return 1;fi
    dst=$(mktemp -d "$HOME/Desktop/Tahoe-Memory.XXXXXX") || { printf '%s\n' '桌面写入失败，请保留终端的结果。' >&2;return 1; }
    for part in summary.txt A.tsv B.tsv C.tsv processes.tsv;do
        if [ -f "$work/$part" ];then cp "$work/$part" "$dst/$part" || return 1;fi
    done
    printf '\n已保存到桌面的 %s 目录。报告可能反映使用了哪些应用类别，请先查看再分享。\n' "$(basename "$dst")"
}
capture A
if [ "$mode" = focus ] || [ "$mode" = compare ] || [ "$mode" = lean ];then
    if [ "$mode" = lean ];then
        response=0
        tune_lean || response=$?
        if [ "$response" -ne 0 ];then
            save_report || exit 4
            if [ "$response" -gt 1 ];then exit 5;fi
            exit 0
        fi
    elif [ "$mode" = focus ];then relieve
    else
        printf '\n%s\n' '现在只改变一项负载。例如暂停视频播放，保持其他条件不变。'
    fi
    if [ "$mode" != lean ];then
        printf '%s' '条件稳定后按回车，继续 B 段。'
        IFS= read -r ans || { save_report;exit 0; }
    fi
    capture B
    awk -v win="$win" -f "$LIB/compare.awk" "$work/A.tsv" "$work/B.tsv" | tee -a "$work/summary.txt" || fail '对照失败。'
    if [ "$mode" = lean ];then
        say_lean 'B 段已结束。保持相同工作量，等待 60 秒后再测 C 段，检查是否回升。'
        sleep 60 || exit 130
        capture C
        awk -v stable="$stable" -v win="$win" -f "$LIB/impact.awk" "$work/A.tsv" "$work/B.tsv" "$work/C.tsv" | tee -a "$work/summary.txt" || exit 3
        awk -v stable="$stable" -f "$LIB/target.awk" "$work/A.tsv" "$work/B.tsv" "$work/C.tsv" | tee -a "$work/summary.txt" || exit 3
    fi
fi
save_report || exit 4
if [ -n "$selected" ];then
    printf '%s\n' '可以重新打开刚才退出的应用。原窗口、通话及未保存内容不保证恢复。'
    for app in $selected;do
        name=$(app_label "$app") || continue
        if yes "重新打开 $name？";then
            /usr/bin/open -b "$app" || printf '请手动重新打开 %s。\n' "$name"
        fi
    done
fi
printf '\n%s\n' '检查完成。若卡顿仍在，请对照活动监视器的“内存”与“CPU”两页。'
