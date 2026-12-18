# SPDX-License-Identifier: MIT
# Sourced only by wifi_test.py in an isolated, per-case working directory.
[ -n "$CASE" ] && [ -d ./AX201-WiFi ] && [ -f ./.fixture ] || exit 99
LAB="$PWD"
export HOME="$LAB" TMPDIR="$LAB"
case "$CASE" in
 restore|cancelrestore|badfile|wrongrestore|alreadyrestored|locagain) printf '%s\n%s\n' '11111111-1111-1111-1111-111111111111' 'AX201-20260101-120000' > "$LAB/AX201-WiFi/location-before";;
esac
if [ "$CASE" = badfile ];then echo 'unexpected' > "$LAB/AX201-WiFi/location-before";fi
case "$CASE" in restore|cancelrestore|wrongrestore|locagain) echo 'AX201-20260101-120000' > "$LAB/new";;esac
mark(){ printf '%s\n' "$*" >> "$LAB/changes"; }
id(){ if [ "$CASE" = root ];then echo 0;else echo 501;fi; }
uname(){ if [ "$1" = -s ];then echo Darwin;else echo 25.6.0;fi; }
sw_vers(){ if [ "$CASE" = wrongbuild ];then echo 25G424;else echo 25G429;fi; }
date(){ echo 20260101-120000; }
kmutil(){
 case "$CASE" in
  old|mix) echo '0 7 com.zxystd.itlwm (2.3.0)' ;;
 esac
 case "$CASE" in
  old|unknown|iocheck) ;;
  *)echo '0 3 com.retropineaple.ForbiddenItlwm (0.7.0)' ;;
 esac
}
ioreg(){
 if [ "$CASE" = iocheck ];then echo '"CFBundleIdentifier" = "com.retropineaple.ForbiddenItlwm"';fi
 echo '"ItlwmStartResult" = "started"'
 echo '"secret" = "SECRET-MYDEVICE"'
 if [ "$CASE" != unknown ] && [ "$CASE" != old ];then
    echo '"ItlwmAWDLBuildCheck" = "verified"'
    echo '"ITLAWDLCoexAdded" = Yes'
 fi
 if [ -f "$LAB/restarted" ] && [ "$CASE" != failure ];then
    echo '"ItlwmScanStats" = "req=11 ok=8 badarg=0 notready=0 busy=0/0/1/0 nochan=0 bgfail=0 stateerr=0 done=30 skipped=0 completed=8 timeout=0 beacons=134 reposted=12 SECRET-MYSSID"'
    echo '"ItlwmScanLast" = "scan done 0x0 after request #11"'
 elif [ "$CASE" = oldbeacons ];then echo '"ItlwmScanStats" = "req=20 ok=20 completed=20 beacons=402"'
 elif [ "$CASE" = empty ];then echo '"ItlwmScanStats" = "req=3 ok=3 completed=3 beacons=0"'
 fi
}
ifconfig(){
 if [ "$CASE" = unclear ];then return 1;fi
 if [ "$CASE" = ipv6 ];then echo 'inet6 2001:db8:1234:abc::1 prefixlen 64';fi
 if [ "$CASE" = active ] || [ "$CASE" = noip ] || { [ "$CASE" = success ] && [ -e "$LAB/restarted" ]; } || { [ "$CASE" = locationok ] && [ -e "$LAB/new" ]; };then
    echo 'status: active'
 else echo 'status: inactive';fi
}
ipconfig(){ if [ "$CASE" = active ] || [ "$CASE" = ipv4 ] || { [ "$CASE" = success ] && [ -f "$LAB/restarted" ]; } || { [ "$CASE" = locationok ] && [ -f "$LAB/new" ]; };then echo '192.0.2.44';else return 1;fi; }
networksetup(){
 case "$1" in
  -listallhardwareports)
    if [ "$CASE" = other ];then echo 'Hardware Port: Wi-Fi';echo 'Device: en1'
    elif [ "$CASE" = chinese ];then echo '硬件端口: Wi-Fi';echo '设备: en0'
    else echo 'Hardware Port: Ethernet';echo 'Device: en1';echo 'Hardware Port: Wi-Fi';echo 'Device: en0';fi
    echo 'Ethernet Address: 02:00:00:00:00:01';;
  -getairportpower)
    if [ "$CASE" = nopower ];then return 1;fi
    if [ "$CASE" = initiallyoff ] || [ -e "$LAB/off" ];then echo 'Wi-Fi Power (en0): Off'
    elif [ "$CASE" = chinese ];then echo 'Wi-Fi 电源 (en0): 打开'
    else echo 'Wi-Fi Power (en0): On';fi;;
  -setairportpower)
    [ "$2" = en0 ] || { mark unexpected;return 1; }
    mark "power-$3"
    if [ "$CASE" = noperm ];then echo 'requires permissions';return 1;fi
    if [ "$3" = off ];then echo 1 > "$LAB/off";else
      if [ "$CASE" = stuck ];then return 1;fi
      if [ "$CASE" = retryon ] && [ ! -e "$LAB/retried" ];then echo 1 > "$LAB/retried";return 1;fi
      mv -f "$LAB/off" "$LAB/restarted" 2>/dev/null || :
    fi;;
  -getcurrentlocation)
    if [ "$CASE" = wrongrestore ];then echo 'SECRET-THIRDPLACE'
    elif [ -f "$LAB/new" ];then cat "$LAB/new"
    else echo 'SECRET-LOCATION';fi;;
  -listlocations)echo 'SECRET-LOCATION';;
  *)mark unexpected;return 1;;
 esac
}
scutil(){
 while read -r verb arg;do
  if [ "$CASE" = unksvc ];then return 1;fi
  case "$verb" in
   list) echo '   subKey [0] = Setup:/Network/Service/ABCDEFAB-ABCD-ABCD-ABCD-ABCDEF123456/Interface';;
   show)
    echo '<dictionary> {'
    if [ "$CASE" = missing ];then echo ' DeviceName : en1';else echo ' DeviceName : en0';fi
    if [ "$CASE" = alreadywifi ] || { [ -f "$LAB/new" ] && [ "$CASE" != badsvc ]; };then echo ' Hardware : AirPort';echo ' Type : IEEE80211'
    else echo ' Hardware : Ethernet';echo ' Type : Ethernet';fi
    echo ' UserDefinedName : SECRET-SERVICE'
    echo '}';;
  esac
 done
}
scselect(){
 if [ -e "$LAB/new" ];then echo ' * 22222222-2222-2222-2222-222222222222 (AX201-20260101-120000)'
 else echo ' * 11111111-1111-1111-1111-111111111111 (SECRET-LOCATION)';fi
}
sudo(){
 if [ "$1" = -n ];then shift;fi
 case "$1" in
  /usr/sbin/networksetup)
   case "$2" in
    -createlocation) mark new
      if [ "$CASE" = createfail ];then return 1;fi
      if [ "$CASE" = autonew ];then echo "$3" > "$LAB/new";fi;;
    -switchtolocation) mark switch
      if [ "$CASE" = switchfail ];then return 1;fi
      echo "$3" > "$LAB/new";;
    *) mark unexpected;return 1;;
   esac;;
  /usr/sbin/scselect)
    if [ "$2" != 11111111-1111-1111-1111-111111111111 ];then mark unexpected;return 1;fi
    mark restore
    mv "$LAB/new" "$LAB/lastnew" ;;
  *)mark unexpected;return 1;;
 esac
}
log(){
 if [ "$CASE" = nolog ];then return 1;fi
 echo '2026-01-01 11:57:01 kernel itlwm: iwx_load_ucode_wait_alive PRIVATE-MYLOCATION'
 echo '2026-01-01 11:57:02 kernel itlwm: iwx_post_alive'
 echo '2026-01-01 11:57:20 kernel itlwm: iwx_stop_device'
 echo '2026-01-01 11:57:21 airportd Driver unavailable 0xe0821804'
 echo '2026-01-01 11:57:23 airportd -536870212 SECRET-MYSSID'
 if [ -e "$LAB/restarted" ] && [ "$CASE" != failure ];then
    echo '2026-01-01 12:00:02 kernel itlwm: iwx_post_alive'
    echo '2026-01-01 12:00:03 airportd Driver available 0xe0821803'
 fi
}
sleep(){
 if [ "$CASE" = locinterrupt ] && [ "$1" = 4 ];then exit 130;fi
 if [ "$CASE" = interrupt ] && [ "$1" = 8 ];then exit 130;fi
 return 0
}
