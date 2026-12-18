# The memory-only path has no settings writes, application controls, timers or jobs.
# The only optional intervention is a single finite macOS cache warning.
pressure_read(){
    local v
    v=$(sysctl -n kern.memorystatus_vm_pressure_level 2>/dev/null) || v=unknown
    printf '%s' "$v"
}
say_lean(){ printf '%s\n' "$1" | tee -a "$work/summary.txt"; }
notice_supported(){
    local help
    [ -x /usr/bin/memory_pressure ] || return 1
    help=$(/usr/bin/memory_pressure -h 2>&1) || :
    case "$help" in *-S*) ;; *) return 1;; esac
    case "$help" in *-s*) return 0;; *) return 1;; esac
}
request_notice(){
    # Let macOS handle authorisation. No file, environment value, or user text
    # is substituted into the privileged command. Do not change -S to -l alone.
    /usr/bin/osascript -e 'do shell script "/usr/bin/memory_pressure -S -l warn -s 3" with administrator privileges' >/dev/null
}
baseline_gate(){
    awk -F '\t' '
    $1=="sample"{next}
    {
        if(NF!=16 || $15 !~ /^[0-9]+([.][0-9]+)?$/ || $3 !~ /^[0-9]+$/ || $3<=0)invalid=1
        if($4!="NORMAL")pressure=1
        if($10 !~ /^[0-9]+$/)invalid=1
        if(n && $10+0!=prev+0)changed=1
        if($15+0>=0.40*$3)above=1
        prev=$10;n++
    }
    END{
        if(n<2 || invalid)print "missing"
        else if(pressure || changed)print "busy"
        else if(!above)print "below"
        else print "ready"
    }' "$1"
}
tune_lean(){
    local why rc
    say_lean '只尝试一次缓存回收，不更改桌面、动画、窗口或登录项，不发出退出请求。'
    why=$(baseline_gate "$work/A.tsv") || why=missing
    case "$why" in
        below) say_lean '本段所有占用估算均低于 40%，无需发送请求。';return 1;;
        busy) say_lean '采样时有压力、压力未知或换出计数变化，跳过模拟警告。请先保存工作，暂停正在进行的高负载任务，待稳定后再试。';return 1;;
        ready) ;;
        *) say_lean '采样数据不足，未发送通知。请在活动监视器确认压力和占用。';return 1;;
    esac
    if ! notice_supported;then
        say_lean '未确认系统支持受限的模拟模式。已停止，不使用其他内存压力命令。'
        return 1
    fi
    printf '%s\n' '系统可以向所有应用发送一次 3 秒的模拟内存警告。应用可自行释放缓存，不会分配大量内存。'
    printf '%s\n' '效果可能是临时的。网页、图片或其他缓存可能重载。在通话、投屏、下载或处理重要工作时请跳过。'
    printf '%s\n' 'macOS 将请求本机授权，只运行系统命令 /usr/bin/memory_pressure -S -l warn -s 3。'
    if ! yes '现在尝试一次？';then
        say_lean '已取消。未发送内存警告。';return 1
    fi
    if [ "$(pressure_read)" != 1 ];then
        say_lean '当前压力已变化或读数不可用，未发出请求。';return 1
    fi
    rc=0
    request_notice || rc=$?
    if [ "$rc" -ne 0 ];then
        say_lean '授权取消或命令没有正常完成。没有重复请求，不作效果判定。请检查活动监视器。'
        return 2
    fi
    say_lean '一次模拟警告已结束。等待 15 秒后测 B 段，随后再测 C 段。期间保持应用和工作量相同。'
    sleep 15 || return 2
    if [ "$(pressure_read)" != 1 ];then
        say_lean '未确认压力恢复正常。停止比较，请在活动监视器复核。';return 2
    fi
    return 0
}
