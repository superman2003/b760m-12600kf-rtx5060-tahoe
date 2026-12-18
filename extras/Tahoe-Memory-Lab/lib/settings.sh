# Sourced by start.command. User preferences only. No login items, daemons or kexts.
# The backup stores individual booleans, not whole preference domains.
pref_read(){
    local domain="$1" key="$2" t v out
    if ! v=$(defaults read "$domain" "$key" 2>&1);then
        case "$v" in
            *"does not exist"*|*"doesn’t exist"*|*"not found"*|*"不存在"*) printf 'absent';return 0 ;;
            *) return 1;;
        esac
    fi
    t=$(defaults read-type "$domain" "$key" 2>/dev/null) || return 1
    case "$t" in *boolean*|*Boolean*|*BOOL*|*布尔*) ;; *) return 1;;esac
    case "$v" in
        1|YES|true|TRUE) out=1;;
        0|NO|false|FALSE) out=0;;
        *) return 1;;
    esac
    printf '%s' "$out"
}
pref_write(){
    case "$3" in
        1) defaults write "$1" "$2" -bool true ;;
        0) defaults write "$1" "$2" -bool false ;;
        *) return 1 ;;
    esac
}
store_ok(){
    [ -n "$HOME" ] && [ -d "$HOME" ] && [ ! -L "$STORE" ] || return 1
    [ -d "$STORE" ] || return 1
    [ -O "$STORE" ] && [ ! -L "$STORE" ]
}
pref(){
    local action="$1" domain="$2" key="$3" desired="$4" label="$5"
    [ "$action" = undo ] || return 1
    local snapshot current saved actual
    snapshot="$STORE/$key"
    if [ -L "$snapshot" ];then printf '跳过异常的备份路径    %s\n' "$label";return 0;fi
    if [ "$action" = undo ] && [ ! -f "$snapshot" ];then return 0;fi
    current=$(pref_read "$domain" "$key") || { printf '系统不允许读取，已跳过    %s\n' "$label";return 0; }
    if [ "$action" = undo ];then
        saved=$(cat "$snapshot") || return 1
        case "$saved" in 0|1|absent) ;; *) printf '备份无法识别，已跳过    %s\n' "$label";return 1;;esac
        if [ "$current" = "$saved" ];then
            printf '该项已恢复    %s\n' "$label"
        elif [ "$current" != "$desired" ];then
            printf '已由用户或系统改动，保留现值    %s\n' "$label";return 0
        else
            if [ "$saved" = absent ];then
                defaults delete "$domain" "$key" >/dev/null 2>&1 || :
            else
                pref_write "$domain" "$key" "$saved" >/dev/null 2>&1 || :
            fi
            actual=$(pref_read "$domain" "$key") || actual=unknown
            if [ "$actual" != "$saved" ];then
                printf '未能恢复，已保留备份    %s\n' "$label";return 1
            fi
            printf '已恢复    %s\n' "$label"
        fi
        rm -f -- "$snapshot" || return 1
        return 0
    fi
    # Older versions wrote these preferences. Only undo remains available.
    return 1
}
tuning(){
    [ "$1" = undo ] || return 1
    local err=0
    STORE="$HOME/Library/Application Support/TahoeMemoryLab/UserSettings-v1"
    if [ ! -d "$STORE" ];then printf '%s\n' '未找到 v1.1 的旧偏好备份，没有改动。';return 0;fi
    store_ok || return 1
    pref undo com.apple.WindowManager StandardHideWidgets 1 '普通桌面小组件原设置' || err=1
    pref undo com.apple.WindowManager StageManagerHideWidgets 1 '台前调度小组件原设置' || err=1
    pref undo com.apple.universalaccess reduceTransparency 1 '透明度原设置' || err=1
    pref undo com.apple.universalaccess reduceMotion 1 '动态效果原设置' || err=1
    pref undo NSGlobalDomain NSQuitAlwaysKeepsWindows 0 '窗口恢复原设置' || err=1
    return "$err"
}
# Accept only the two integer fields produced by WindowsReference.ps1.
# Windows copies may end with CRLF even if read on a Unix volume.
windows_reference(){
    [ -f "$1" ] && [ ! -L "$1" ] || return 0
    awk 'NR==1 {sub(/\r$/, "", $0)
          if(NF==2 && $1~/^[0-9]+$/ && $2~/^[0-9]+$/ &&
             $1>0 && $1+0<=$2+0 && $2+0<16777216) ref=$1}
         END { if(NR==1 && ref!="") print ref }' "$1"
}
