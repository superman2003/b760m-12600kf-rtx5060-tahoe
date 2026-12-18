#!/bin/sh
# Local macOS diagnostics for this AX201 build. Does not alter system preferences or EFI.
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH LC_ALL=C LANG=C
case "$#" in
    0) mode=offline;;
    1) case "$1" in --network) mode=network;;--offline) mode=offline;;*) printf '%s\n' '参数仅支持 --network 或 --offline';exit 2;;esac;;
    *) exit 2;;
esac
if [ "$(uname -s)" != Darwin ];then printf '%s\n' '请进入 macOS 后运行。';exit 2;fi
os=$(sw_vers -productVersion 2>/dev/null)
build=$(sw_vers -buildVersion 2>/dev/null)
kernel=$(uname -r)
printf 'AX201 03 测试    macOS %s（%s）    Darwin %s\n' "$os" "$build" "$kernel"
printf '%s\n' '只读核对已加载组件与系统接口。不显示网络名、密码、账号、地址或设备名。'
if [ "$build" != 25G429 ] || [ "$kernel" != 25.6.0 ];then
    printf '%s\n' '注意：当前构建或内核版本与 03 的适配目标不同。请先复核兼容性。'
fi
exts=$(kmutil showloaded --list-only 2>/dev/null | awk '
{for(i=1;i<=NF;i++) if($i ~ /\.(ForbiddenItlwm|AirportItlwm|itlwm|BlueToolFixup|IntelBTPatcher|IntelBluetoothFirmware|BTLEAdvFixup|IntelBTUnified)$/)print $i}')
registry=$(ioreg -l -w0 2>/dev/null | awk '
/"CFBundleIdentifier" = "(com\.retropineaple|org\.forbiddenitlwm)\.ForbiddenItlwm"/ {print "fi"}
/"CFBundleIdentifier" = "com\.zxystd\.itlwm"/ {print "legacy"}
/"CFBundleIdentifier" = "com\.zxystd\.AirportItlwm"/ {print "ai"}
/"CFBundleIdentifier" = "(com\.retropineaple|org\.forbiddenitlwm)\.BTLEAdvFixup"/ {print "ble"}
/"ItlwmAWDLBuildCheck" = "verified"/ {print "verified"}
/"ItlwmAWDLBuildCheck" = "off/ {print "off"}
/"ITLAWDLCoexAdded" = (Yes|1|true)/ {print "added"}
/"ITLAWDLCoexCountryLearned" = (Yes|1|true)/ {print "country"}
/"ITLAWDLCoexChannel" = [0-9]+/ {sub(/^.*"ITLAWDLCoexChannel" = /,"");sub(/[^0-9].*$/,"");if($0+0>0 && $0+0<234)print "channel",$0}
' | sort -u)
has(){ printf '%s\n' "$exts" |grep -Fxq "$1"; }
flag(){ printf '%s\n' "$registry" | grep -Fxq "$1"; }
printf '\n%s\n' '1  当前引导'
fi03=no; old=no; air=no; bt=no; patch=no; firmware=no; fixup=no; arg=no
if has com.retropineaple.ForbiddenItlwm || has org.forbiddenitlwm.ForbiddenItlwm || flag fi;then fi03=yes;fi
if has com.zxystd.itlwm || flag legacy;then old=yes;fi
if has com.zxystd.AirportItlwm || flag ai;then air=yes;fi
if has com.retropineaple.BTLEAdvFixup || has org.forbiddenitlwm.BTLEAdvFixup || flag ble;then bt=yes;fi
if has com.zxystd.IntelBTPatcher || has com.zxystd.IntelBTUnified;then patch=yes;fi
if has com.zxystd.IntelBluetoothFirmware;then firmware=yes;fi
if has as.acidanthera.BlueToolFixup;then fixup=yes;fi
if sysctl -n kern.bootargs 2>/dev/null | awk '{for(i=1;i<=NF;i++)if($i=="-btleadv")found=1} END{exit !found}'; then arg=yes; fi
printf '  ForbiddenItlwm=%s   BTLEAdvFixup=%s   -btleadv=%s\n' "$fi03" "$bt" "$arg"
printf '  IntelBluetoothFirmware=%s   BlueToolFixup=%s\n' "$firmware" "$fixup"
printf '  itlwm=%s   AirportItlwm=%s   IntelBTPatcher/IntelBTUnified=%s\n' "$old" "$air" "$patch"
if { [ "$fi03" = yes ] && { [ "$old" = yes ] || [ "$air" = yes ]; }; } || { [ "$bt" = yes ] && [ "$patch" = yes ]; };then
    printf '%s\n' '警告：发现冲突组合。请停止测试，并在 Windows 按说明回退。'
    exit 3
fi
if [ "$old" = yes ];then
    printf '%s\n' '当前运行旧 itlwm，仍应通过 HeliPort 联网，尚不能据此测试 03。'
elif [ "$fi03/$bt/$arg" = yes/yes/yes ];then
    printf '%s\n' '关键驱动和参数符合 03 组合。'
else
    printf '%s\n' '尚不能确认 03 完整加载。no 仅表示当前命令没有找到对应证据。'
fi
printf '\n%s\n' '2  Wi-Fi'
port=$(networksetup -listallhardwareports 2>/dev/null | awk '
/Hardware Port:|硬件端口/ {wi=($0 ~ /Wi-Fi|AirPort|Wi‑Fi|无线局域网/)}
wi && $NF~/^en[0-9]+$/ {print $NF;exit}')
if [ -z "$port" ];then
  port=$(ioreg -r -c IO80211Interface -l -w0 2>/dev/null | awk -F'"' '/"BSD Name" = "en[0-9]+"/ {print $4;exit}')
fi
case "$port" in en[0-9]|en[0-9][0-9]|en[0-9][0-9][0-9]) ;; *) port= ;;esac
if [ -z "$port" ];then
    printf '%s\n' '没有找到系统无线接口。请复核“系统设置 → Wi-Fi”和驱动状态。'
else
    link=$(ifconfig "$port" 2>/dev/null | awk '/status:/ {print $2;exit}')
    case "$link" in active|inactive) ;; *) link=unknown;; esac
    printf '  Wi-Fi 接口 %s    链路 %s\n' "$port" "$link"
    ip=$(ipconfig getifaddr "$port" 2>/dev/null)
    case "$ip" in ''|169.254.*|0.0.0.0) printf '%s\n' '尚未确认有效的 IPv4 地址。';;*)printf '%s\n' '已取得 IPv4 地址。';;esac
    if [ "$mode" = network ] && [ "$link" = active ];then
        status=$(curl -q --silent --noproxy '*' --interface "$port" --connect-timeout 4 --max-time 9 -o /dev/null -w '%{http_code}' 'https://www.apple.com/library/test/success.html' 2>/dev/null)
        case "$status" in
          200)printf '%s\n' '苹果测试页 HTTP 200。请再用浏览器打开普通网页。';;
          3??)printf '%s\n' '测试页重定向，可能需要网络认证。';;
          *)printf '%s\n' '测试页未返回预期结果。请结合代理、其他站点和浏览器实测判断。';;
        esac
    fi
fi
printf '\n%s\n' '3  蓝牙与隔空投送'
state=$(system_profiler SPBluetoothDataType -detailLevel mini -timeout 10 2>/dev/null | awk -F ': *' '/^[ \t]*(State|状态):/{print $2;exit}')
case "$state" in On|on|开启|打开|已打开) printf '%s\n' '蓝牙已开启。';;Off|off|已关闭|关闭) printf '%s\n' '蓝牙未开启。';;*)printf '%s\n' '请在控制中心查看蓝牙开关。';;esac
if flag verified;then printf '%s\n' 'AWDL 构建校验通过。';elif flag off;then printf '%s\n' '驱动报告 AWDL 未启用。';else printf '%s\n' '未读到 AWDL 构建验证状态。';fi
if flag added;then printf '%s\n' '驱动报告已添加 AWDL 共存接口。';fi
if flag country;then printf '%s\n' '驱动已学习到地区信息。';fi
printf '%s\n' "$registry" |awk '$1=="channel" && $2~/^[0-9]+$/ {print "AWDL 信道 " $2}'
if ifconfig awdl0 >/dev/null 2>&1;then printf '%s\n' '检测到 awdl0。';else printf '%s\n' '未检测到 awdl0。';fi
printf '%s\n' '请用自己的 iPhone 和访达各发送一张测试图片，分别打开文件确认。发现设备不代表传输成功。'
printf '\n%s\n' '4  隔空播放'
if [ "$mode" = network ] && command -v dns-sd >/dev/null 2>&1;then
    printf '%s\n' '正在观察局域网隔空播放广播，约 6 秒。'
    result=$(
     { dns-sd -B _airplay._tcp local. 2>/dev/null &
       proc=$!
       sleep 6
       if kill -0 "$proc" 2>/dev/null;then kill -TERM "$proc" 2>/dev/null || :;fi
       wait "$proc" 2>/dev/null || :
     } | awk '/[[:space:]]Add[[:space:]]/ && /_airplay\._tcp/ {seen=1} END {print (seen?1:0)}'
    )
    if [ "$result" = 1 ];then printf '%s\n' '发现隔空播放服务，可能也包含当前电脑。';else printf '%s\n' '未观察到广播，检查接收器、访客网络与路由器设备隔离。';fi
else
    printf '%s\n' '跳过在线与局域网测试。联网后可加 --network 参数重试。'
fi
printf '%s\n' '请分别验证手机 → Mac 和 Mac → 电视，检查画面及声音。没有自动发起投屏、发送文件或修改任何设置。'
