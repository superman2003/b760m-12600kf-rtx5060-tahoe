#!/bin/bash
# AX201, internal 1401, 25G429. Run as the signed-in user, never sudo the whole script.
# Locally generated report contains counts & fixed labels only.
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH LC_ALL=C LANG=C
umask 077
set -u
case "$#" in 0) mode=repair;; 1) mode=$1;; *) exit 2;; esac
case "$mode" in
  --help|-h)
    printf '%s\n' 'WiFi.command         在本机离线检查，确认后重启一次无线电。' \
      '--check              仅检查，保留脱敏报告。' \
      '--location           单独试用全新的网络位置，需确认。' \
      '--restore            切回试用前的网络位置，需确认。'
    exit 0;;
  repair|--check|--location|--restore) ;;
  *) printf '%s\n' '参数无效，请用 --help。'; exit 2;;
esac
if [ "$(uname -s)" != Darwin ]; then printf '%s\n' '请进入 macOS 后在终端运行。'; exit 2; fi
if [ "$(id -u)" = 0 ]; then printf '%s\n' '请用登录用户直接运行，不要在整条命令前加 sudo。'; exit 2; fi
case "$HOME" in /*) ;; *) exit 2;; esac
base="$HOME/AX201-WiFi"
if [ -L "$base" ] || ! mkdir -p "$base" || [ ! -O "$base" ];then printf '%s\n' '报告目录不可用，未改动网络。';exit 2;fi
report=$(mktemp "$base/Report-$(date +%Y%m%d-%H%M%S)-XXXXXX") || exit 2
say(){ printf '%s\n' "$*"; printf '%s\n' "$*" >> "$report"; }
ask(){
    printf '\n%s\n> ' "$1"
    answer=''
    IFS= read -r answer || return 1
    [ "$answer" = "$2" ]
}
power(){
    networksetup -getairportpower "$iface" 2>/dev/null | awk '
    /[(]en0[)]/ || /Wi-Fi|AirPort|无线局域网/ {
     if($0 ~ /(: |：|[ \t])(On|on|开|开启|打开|已开启|已打开)[ \t]*$/)s="on"
     if($0 ~ /(: |：|[ \t])(Off|off|关|关闭|已关闭)[ \t]*$/)s="off"
    } END{print s?s:"unknown"}'
}
link(){
    ifconfig "$iface" 2>/dev/null | awk '
    $1=="status:" && ($2=="active"||$2=="inactive"){s=$2}
    END{print s?s:"unknown"}'
}
ipv4(){
    ipconfig getifaddr "$iface" 2>/dev/null | awk -F. 'NF==4 && $1~/^[1-9][0-9]*$/ && !($1==169 && $2==254) && $1!=127{a=1} END{print a?"yes":"no"}'
}
can_cycle(){
    [ "$(link)" = inactive ] && [ "$(ipv4)" = no ] || return 1
    ifconfig "$iface" 2>/dev/null | awk '
     $1=="inet6" && $2!~/^fe80:/ && $2!="::1"{a=1}
     /status: inactive/{down=1}
     END{exit(a||!down)}'
}
# Read the active SystemConfiguration service instead of relying on a translated service name.
service(){
    ids=$(printf 'list Setup:/Network/Service/.*/Interface\n' | scutil 2>/dev/null |
        awk -F/ '/Setup:\/Network\/Service\/[0-9A-Fa-f-]+\/Interface[ \t]*$/{if(length($4)==36)print $4}' | head -n 32)
    if [ -z "$ids" ];then printf '%s\n' unknown;return;fi
    for uuid in $ids; do printf 'show Setup:/Network/Service/%s/Interface\n' "$uuid"; done |
    scutil 2>/dev/null | awk -v dev="$iface" '
      function record(){
        if(d==dev){
          if(h=="AirPort" || h=="Wi-Fi" || t=="IEEE80211")w=1
          else if(h=="Ethernet" && t=="Ethernet")eth=1
          else other=1
        }
        d="";h="";t=""
      }
      /<dictionary>/{record()}
      $1=="DeviceName" && $2==":" {d=$3}
      $1=="Hardware" && $2==":" {h=$3}
      $1=="Type" && $2==":" {t=$3}
      END{record();print (w?"wifi":eth?"ethernet":other?"unknown":"missing")}'
}
drivercheck(){
    loaded=$(kmutil showloaded --list-only 2>/dev/null | awk '{
        for(i=1;i<=NF;i++) {
          if($i~/[.]ForbiddenItlwm$/)print "native"
          if($i=="com.zxystd.itlwm" || $i=="com.zxystd.AirportItlwm")print "other"
        }
    }')
    reg=$(ioreg -l -w0 2>/dev/null | awk '
        /"CFBundleIdentifier" = "(com[.]retropineaple|org[.]forbiddenitlwm)[.]ForbiddenItlwm"/ {print "native"}
        /"ItlwmAWDLInterfaceBuild" = "forbidden-/ {print "native"}
        /"CFBundleIdentifier" = "com[.]zxystd[.](itlwm|AirportItlwm)"/ {print "other"}
    ')
    case "$loaded $reg" in *other*) printf '%s\n' other;; *native*)printf '%s\n' native;; *)printf '%s\n' unknown;;esac
}
wifiport(){
    p=$(networksetup -listallhardwareports 2>/dev/null | awk '
      /Hardware Port:|硬件端口|硬體連接埠/ {wi=($0~/Wi-Fi|AirPort|Wi‑Fi|无线局域网|無線區域網路/)}
      wi && $NF~/^en[0-9]+$/{print $NF;exit}')
    if [ -z "$p" ];then
       p=$(ioreg -r -c IO80211Interface -l -w0 2>/dev/null |
          awk -F'"' '/"BSD Name" = "en[0-9]+"/{print $4;exit}')
    fi
    if [ -z "$p" ];then
        p=$(networksetup -getairportpower en0 2>/dev/null | awk '/(Wi-Fi|AirPort|无线局域网).*[(]en0[)]/{print "en0";exit}')
    fi
    case "$p" in en0)printf '%s\n' en0;; *)printf '%s\n' other;; esac
}
radio_data(){
    ioreg -l -w0 2>/dev/null | awk -F'"' '
      $2=="ItlwmStartResult" && $4~/^(started|failed)$/ {init=$4}
      $2=="ItlwmAWDLBuildCheck" {aw=($4=="verified"?"verified":($4~/^off/?"off":"other"))}
      $2=="ITLAWDLCoexAdded" {co=($3~/[ =](Yes|true|1)$/?"yes":"no")}
      $2=="ItlwmScanStats" {
        n=split($4,z," ")
        for(i=1;i<=n;i++)if(z[i]~/^(req|ok|notready|badarg|nochan|bgfail|stateerr|skipped|completed|timeout|beacons|reposted)=[0-9]+$/ || z[i]~/^busy=[0-9]+\/[0-9]+\/[0-9]+\/[0-9]+$/)stats=stats" "z[i]
      }
      $2=="ItlwmScanLast" && $4~/^scan done 0x[0-9a-fA-F]+ after request #[0-9]+$/ {split($4,s," ");last=s[3]}
      END {
        print "driver="(init?init:"?")" AWDL="(aw?aw:"?")" coex="(co?co:"?")" last="(last?last:"?")" " (stats?stats:"req=? beacons=?")
      }'
}
logs(){
    # Inspect only recent system Wi-Fi messages, never print the messages themselves.
    log show --last 12m --style compact --info --predicate '(process == "kernel" AND (eventMessage CONTAINS[c] "iwx_load_ucode_wait_alive" OR eventMessage CONTAINS[c] "iwx_post_alive" OR eventMessage CONTAINS[c] "iwx_stop_device")) OR (process == "airportd" AND (eventMessage CONTAINS "-536870212" OR eventMessage CONTAINS[c] "driver not available" OR eventMessage CONTAINS[c] "driver unavailable" OR eventMessage CONTAINS[c] "driver available" OR eventMessage CONTAINS[c] "0xe082180"))' 2>/dev/null |
    awk '
      /^20[0-9][0-9]-/{
        n++;x=tolower($0)
        if(x~/iwx_load_ucode_wait_alive/){a++;last="wait"}
        if(x~/iwx_post_alive/){b++;last="ready"}
        if(x~/iwx_stop_device/){c++;last="stop"}
        if(x~/-536870212/)err++
        if(x~/driver (not available|unavailable)|0xe0821804/){no++;status="unavailable"}
        if(x~/driver available|0xe0821803/)status="available"
      }
      END{if(n)printf "wait=%d post_alive=%d stop=%d last_fw=%s scan_err_lines=%d unavailable=%d availability=%s\n",a,b,c,(last?last:"?"),err,no,(status?status:"?");else print "logs=unknown"}'
}
snap(){
    state=$(link);ip=$(ipv4);pow=$(power);svc=$(service);diag=$(radio_data)
    say "[$1] en0  power=$pow link=$state ipv4=$ip service=$svc"
    say "$diag"
    rec=$(logs);say "近 12 分钟  $rec"
    heard=$(printf '%s\n' "$diag" | awk '{for(i=1;i<=NF;i++)if($i~/^beacons=[0-9]+$/){split($i,a,"=");print a[2];exit}}')
    donecount=$(printf '%s\n' "$diag" | awk '{for(i=1;i<=NF;i++)if($i~/^completed=[0-9]+$/){split($i,a,"=");print a[2];exit}}')
}
pending=0
locpending=0
iface=en0
finish(){
    if [ "$locpending" = 1 ] && [ -f "$backup" ];then
        if active_test "$testname" && valid_id "$original";then
            say '试用位置的流程被打断，尝试切回原位置。'
            sudo -n /usr/sbin/scselect "$original" >/dev/null 2>&1 || :
            sleep 2
        fi
        if [ "$(current_id)" = "$original" ];then
            say '已确认在原位置。可用 --restore 核对并归档回退记录。'
        else
            say '请在苹果菜单 → 位置中切回原位置，或运行本脚本加 --restore。'
        fi
    fi
    if [ "$pending" = 1 ]; then
        if [ "$(power)" != on ]; then
            networksetup -setairportpower "$iface" on >/dev/null 2>&1 || :
            sleep 2
        fi
        if [ "$(power)" != on ];then
            say '没能确认 Wi-Fi 已重新打开，请现在用控制中心手动打开。'
        fi
    fi
    printf '\n报告保存在个人文件夹的 AX201-WiFi/%s。无需上传原始日志。\n' "$(basename "$report")"
}
trap finish EXIT
trap 'exit 130' INT TERM HUP
current_id(){
    scselect 2>/dev/null | awk '/^[ \t]*\*/ {sub(/^[ \t]*\*[ \t]*/,"");if(length($1)==36 && $1~/^[a-fA-F0-9-]+$/)print $1;exit}'
}
valid_id(){ printf '%s\n' "$1" | grep -Eq '^[[:xdigit:]]{8}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{4}-[[:xdigit:]]{12}$'; }
active_test(){
    networksetup -getcurrentlocation 2>/dev/null | grep -Fxq "$1"
}
backup="$base/location-before"
restore_location(){
    locpending=0
    if [ ! -f "$backup" ] || [ -L "$backup" ] || [ ! -O "$backup" ];then say '未找到本工具的切换记录。可从苹果菜单的“位置”切回先前设置。';return 3;fi
    original=$(sed -n '1p' "$backup")
    testname=$(sed -n '2p' "$backup")
    if ! valid_id "$original" || ! printf '%s\n' "$testname" | grep -Eq '^AX201-[0-9]{8}-[0-9]{6}$';then
        say '记录不完整，未操作。可从苹果菜单的“位置”切回原设置。';return 3
    fi
    if [ "$(current_id)" = "$original" ];then
        say '当前已经在原网络位置。'
    elif ! active_test "$testname";then
        say '当前是其他网络位置，未切换。请从苹果菜单的“位置”选择原设置。';return 3
    else
        if [ "$1" = manual ];then
            ask '切回原网络位置会短暂断开现有连接。输入 R 并回车确认，其他输入取消。' R || return 0
        fi
        if ! active_test "$testname";then return 3;fi
        if ! sudo /usr/sbin/scselect "$original" >/dev/null; then
            say '未能自动恢复，请在苹果菜单 → 位置中选择之前的位置。';return 4
        fi
        sleep 2
        if [ "$(current_id)" != "$original" ]; then say '请在苹果菜单 → 位置中核对原位置。';return 4;fi
        say '已切回原网络位置。测试位置保留，原服务未删除。'
    fi
    completed="$base/location-restored-$(date +%Y%m%d-%H%M%S)-$$"
    [ -e "$completed" ] || mv -n "$backup" "$completed" || :
}
try_location(){
    if [ -e "$backup" ] || [ -L "$backup" ];then
        say '检测到先前的位置记录，未创建新位置。可用 --restore 切回，或在苹果菜单 → 位置中切换。';return 3
    fi
    if [ "$svc" = wifi ];then say '当前已有无线服务，无需新建位置。';return 0;fi
    if [ "$svc" != ethernet ] && [ "$svc" != missing ];then say '无法核实服务类型，未改动位置。请在系统设置 → 网络中查看 Wi-Fi 服务。';return 3;fi
    if ! can_cycle;then say '无线接口可能正在使用，未切换。';return 3;fi
    original=$(current_id)
    if ! valid_id "$original";then say '未读到原位置标识，保持原状。';return 3;fi
    testname="AX201-$(date +%Y%m%d-%H%M%S)"
    say '可尝试让 macOS 用当前硬件重新生成一组服务。原网络位置会保留。'
    say '新位置可能暂时没有原有代理、VPN、DNS 和有线或 USB 网络设置。依赖这些设置时先不要切换。'
    say '原位置可从苹果菜单 → 位置切回，或运行本脚本并加 --restore。'
    if ! ask '只有看到附近网络却仍无法连接、且没有其他正在使用的网络时，才输入 L 并回车。直接回车跳过。' L;then
        say '未切换网络位置。';return 0
    fi
    if ! can_cycle || [ "$original" != "$(current_id)" ];then say '网络状态已改变，停止。';return 3;fi
    if networksetup -listlocations 2>/dev/null | grep -Fxq "$testname";then say '位置名已存在，停止。';return 3;fi
    if ! (set -C; printf '%s\n%s\n' "$original" "$testname" > "$backup");then say '未能保存回退记录，未改动位置。';return 3;fi
    locpending=1
    say 'macOS 可能要求在本机终端输入管理员登录密码，输入时不显示字符。不需要在此输入 Wi-Fi 密码。'
    if ! sudo /usr/sbin/networksetup -createlocation "$testname" populate >/dev/null;then
        say '创建未完成。请检查苹果菜单 → 位置。';restore_location auto || :;return 4
    fi
    if [ "$(current_id)" = "$original" ];then
        if ! sudo /usr/sbin/networksetup -switchtolocation "$testname" >/dev/null;then
            say '未完成切换，正在核对原位置。';restore_location auto || :;return 4
        fi
    fi
    sleep 4
    if ! active_test "$testname";then
        say '没有确认切换成功，正在核对原位置。'; restore_location auto || :;return 4
    fi
    say "正在使用测试位置 $testname。"
    snap '新网络位置'
    if [ "$svc" != wifi ];then
        say '新位置里未确认生成 Wi-Fi 服务，尝试自动切回。'
        restore_location auto || return 4
        say '如需手动试验，在系统设置 → 网络 → 更多 → 位置 → 编辑位置中新建位置，再在新位置中添加 Wi-Fi 服务。'
        return 4
    fi
    say '已核实新位置中有 en0 无线服务。请在 Wi-Fi 设置中选自己的网络。'
    printf '%s\n' '连接后回车复查，或输入 R 回车切回先前位置。'
    answer=''
    IFS= read -r answer || :
    if [ "$answer" = R ];then restore_location auto;return $?;fi
    snap '试连后'
    if [ "$state" != active ] || [ "$ip" != yes ];then
        say '未同时确认无线链路和 IPv4 地址，默认切回旧位置。'
        if ! ask '确实要保留测试位置时输入 K，直接回车切回原位置。' K;then
            restore_location auto;return $?
        fi
    fi
    locpending=0
    say '保留测试位置。可从苹果菜单 → 位置切回，或运行本脚本加 --restore。'
}
show_result(){
    if [ "$state" = active ] && [ "$ip" = yes ];then
        say '结果 A    en0 链路已连接并取得 IPv4 地址。请用浏览器验证能否上网。'
    elif [ "$state" = active ];then
        say '结果 B    无线链路已建立，未确认 IPv4。请到 Wi-Fi 详情检查地址及 DHCP。'
    elif [ "$pow" = off ];then
        say '结果 C    Wi-Fi 仍关闭。请在控制中心打开。'
    elif [ "$changed" = yes ];then
        say '结果 D    本次操作后驱动新收到了周围网络的信标。请看“其他网络”是否出现列表。'
    elif [ -n "$heard" ] && [ "$heard" -gt 0 ];then
        say '结果 F    本次启动曾收到信标。不能据此判断现在的列表是否恢复。'
    elif [ -n "$donecount" ] && [ "$donecount" -gt 0 ];then
        say '结果 G    本次启动有扫描完成记录，未确认收到信标。'
    elif [ "$laststate" = stopped ];then
        say '结果 E    最近有驱动停止或不可用记录，未确认扫描恢复。'
    else
        say '结果 H    暂未确认驱动完成扫描，请看系统 Wi-Fi 列表或保存本报告。'
    fi
    if [ "$svc" = ethernet ] && [ "$state" != active ];then say '当前 en0 绑定了以太网服务。若已能搜到网络却仍连不上，可单独测试新位置。';fi
}
changed=no
laststate=unknown
check_last(){
    case "$rec" in *'last_fw=stop '*|*'last_fw=wait '*)laststate=stopped;; *'last_fw=ready '*)laststate=ready;; *'availability=unavailable'*)laststate=stopped;; *) laststate=unknown;;esac
}
say 'AX201  原生 Wi-Fi 恢复与检查    03 / 25G429'
if [ "$mode" = --restore ];then restore_location manual;exit $?;fi
if [ "$(sw_vers -buildVersion)" != 25G429 ] || [ "$(uname -r)" != 25.6.0 ];then
    say '当前系统版本与本机 03 的目标不一致，未进行无线调整。';exit 3
fi
driver=$(drivercheck)
port=$(wifiport)
say "驱动检查  $driver    无线接口  $port"
if [ "$driver" != native ] || [ "$port" != en0 ];then
    say '未同时确认 ForbiddenItlwm 和无线 en0。停止自动操作，未改动任何服务。'
    say "$(radio_data)";say "$(logs)";exit 3
fi
snap '初始状态'
check_last
before=$heard
if [ "$mode" = --check ];then show_result;exit 0;fi
if [ "$mode" = --location ];then try_location;exit $?;fi
if ! can_cycle;then
    say '接口已有链路或地址，或状态不明确。跳过无线重启。'
    show_result;exit 0
fi
say '请先在系统设置 → Wi-Fi 展开“其他网络”。已经能搜到时请直接在系统里连接。'
if [ "$pow" != on ];then
    say '没有确认 Wi-Fi 处于打开状态。请手动打开，等 30 秒后再试。'
    show_result;exit 3
fi
if ! ask '如果列表仍空，按回车重启一次 Wi-Fi，无线会关闭 10 秒。输入其他内容再回车跳过。' '';then
    say '已跳过重启。若已能搜到网络，请尝试连接。'
    snap '手动检查'
else
    if ! can_cycle || [ "$(power)" != on ] || [ "$(wifiport)" != en0 ];then
        say '无线状态已改变，跳过操作。';snap '复核';check_last;show_result;exit 0
    fi
    confirmed=0
    pending=1
    networksetup -setairportpower "$iface" off >/dev/null 2>&1 || :
    sleep 2
    if [ "$(power)" = off ];then
        confirmed=1
        say '已确认系统 Wi-Fi 关闭。稍等片刻，接下来会自动打开。'
        sleep 8
        networksetup -setairportpower "$iface" on >/dev/null 2>&1 || :
        sleep 3
    else
        say '未能确认系统接受了关闭请求。'
    fi
    if [ "$(power)" = on ];then
        pending=0
    else
        networksetup -setairportpower "$iface" on >/dev/null 2>&1 || :
        sleep 2
        if [ "$(power)" = on ];then pending=0;fi
    fi
    if [ "$pending" = 1 ];then
        say '请先到 macOS 控制中心手动打开 Wi-Fi，随后重新检查。';exit 4
    fi
    if [ "$confirmed" = 0 ];then
        say '未能确认开关切换成功。可在系统设置中手动关闭 Wi-Fi 10 秒再打开。'
        printf '%s\n' '手动处理后按回车检查。不想继续时可按 Ctrl+C 退出。'
        IFS= read -r answer || :
    fi
    say '请展开“其他网络”并保持打开，约 30 秒后复查。'
    sleep 30
    snap '操作后'
fi
if [ -n "$heard" ] && [ -n "$before" ] && [ "$heard" -gt "$before" ];then changed=yes;fi
check_last
show_result
if [ "$state" = active ] || [ "$ip" = yes ];then exit 0;fi
printf '\n%s\n' '如果已搜到网络，请现在从系统设置试连。不要在终端输入 Wi-Fi 密码。'
if ask '试连后输入 Y 回车复查。列表仍为空时，直接回车结束。' Y;then
    snap '尝试连接后'
    check_last
    show_result
    if [ "$state" = inactive ] && [ "$ip" != yes ] && { [ "$svc" = ethernet ] || [ "$svc" = missing ]; };then
        try_location;exit $?
    fi
else
    snap '结束前'
    check_last
    if [ -n "$heard" ] && [ -n "$before" ] && [ "$heard" -gt "$before" ];then changed=yes;fi
    show_result
    if [ "$state" = active ] || [ "$ip" = yes ];then exit 0;fi
    say '如仍全空，请保留报告。可以正常关机，待完全关闭后等 30 秒，再由 OpenCore 直接启动一次 macOS。'
    say '有线网络或此前可用的手机 USB 网络可以临时联网。未改引导、隔空投送配置或其他网络服务。'
fi
exit 0
