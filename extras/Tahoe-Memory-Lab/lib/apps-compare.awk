# Display only known app groups. A working set and RSS are approximate peers.
BEGIN {
    FS="\t"
    names[1]="WeChat";names[2]="QQ";names[3]="ChatGPT";names[4]="DWM"
    for(i=1;i<=4;i++)enabled[names[i]]=1
}
function num(x){return x~/^[0-9]+([.][0-9]+)?$/}
FILENAME==ARGV[1] {
    sub(/\r$/,"")
    if(FNR==1){if($0!="group\tcount\tws_mib\tprivate_ws_mib")invalid=1;next}
    g=$1
    if(NF!=4 || !(g in enabled) || seen[g]++){invalid=1;next}
    if($2=="NA"&&$3=="NA"&&$4=="NA")next
    if(!num($2)||!num($3)||!num($4)||$2<1||$3<1||$4+0>$3+0){invalid=1;next}
    win[g]=$3; priv[g]=$4; pcount[g]=$2
    next
}
$1==stage && NF==6 && num($2) && num($4) && num($5){
    g=$3
    if(g=="ChatGPT-Codex")g="ChatGPT"
    if(g=="WindowServer")g="DWM"
    if(!(g in enabled))next
    if(record[g,$2]++)invalid=1
    cnt[g]++;mem[g]+=$4;macn[g]+=$5
}
END {
    if(invalid || !seen["WeChat"] || !seen["QQ"] || !seen["ChatGPT"] || !seen["DWM"]){
        print "Windows 分组基线无法解析，本段跳过跨系统对照。";exit
    }
    print "\n同类进程对照（MiB）。正差表示本段 Mac 驻留量较大。"
    printf "%-21s %9s %10s %10s %11s\n","Group","Win WS","Win private","Mac RSS","RSS - WS"
    for(i=1;i<=4;i++){
        k=names[i];have=(k in win); comparable=(cnt[k]==samples && samples>0)
        a=have?sprintf("%.0f",win[k]):"NA"; p=have?sprintf("%.0f",priv[k]):"NA"
        m=comparable?sprintf("%.0f",mem[k]/samples):"NA"
        d=(have&&comparable&&stable=="yes"&&k!="DWM"&&samples>1)?sprintf("%+.0f",mem[k]/samples-win[k]):"--"
        printf "%-21s %9s %11s %10s %11s\n",(k=="DWM"?"DWM / WindowServer":k),a,p,m,d
    }
    if(stable!="yes" || samples<2)print "未确认三个应用持续在场或只有单次读数，不计算差值。"
    print "Win WS 和 Mac RSS 均可重复计入共享页。Win private 仅作参考。DWM 与 WindowServer 只并列展示。"
    print "进程拆分和共享方式不同，不能将各行差值相加当作整机差距。"
}
