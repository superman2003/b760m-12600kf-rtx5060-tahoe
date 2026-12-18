# Summaries from measurements only. No made-up pressure score or RAM target.
BEGIN { FS="\t" }
function numeric(v) {return v ~ /^[0-9]+([.][0-9]+)?$/}
function fmt(v) { return numeric(v)?sprintf("%.1f",v):"未知" }
function point(i){return fmt(first[i]) " → " fmt(last[i])}
function delta(i,    d) {
    if(!numeric(first[i])||!numeric(last[i]))return "未知"
    d=last[i]-first[i]
    if(i>=9&&i<=11) {
        if(reset[i] || d<0) return "计数中断"
        return sprintf("%.0f",d)
    }
    return sprintf("%+.1f",d)
}
$1=="sample" {next}
NF!=16 || !numeric($1) || !numeric($2) || !numeric($3) ||
 !numeric($14) || ($4!="NORMAL"&&$4!="WARN"&&$4!="CRITICAL"&&$4!="UNKNOWN") {bad=1;next}
{
    if(n && ($2<last[2]||$14!=first[14]||$3!=first[3]))bad=1
    if(n)for(i=9;i<=11;i++){
        if(numeric($i)&&numeric(last[i])&&$i+0<last[i]+0)reset[i]=1
        if(!numeric($i))reset[i]=1
    }
    for(i=1;i<=NF;i++){ if(!n)first[i]=$i;last[i]=$i }
    n++;levels[$4]++
    if(numeric($13)){ cpu+=$13;nc++ }
    if(numeric($5) && $5>maxswap)maxswap=$5+0
    if(numeric($7) && $7>maxcomp)maxcomp=$7+0
}
END {
    if(!n||bad){print "没有可比较的完整采样，结果作废。" > "/dev/stderr";exit 3}
    printf "\n共 %d 次，跨度 %.0f 秒，物理内存 %.1f GiB，每页 %.0f 字节\n",n,last[2]-first[2],last[3]/1024,last[14]
    printf "压力采样次数    正常 %d    警告 %d    严重 %d    未知 %d\n",levels["NORMAL"],levels["WARN"],levels["CRITICAL"],levels["UNKNOWN"]
    if(numeric(last[15])){
        printf "估算使用 %.2f / %.1f GiB（%.1f%%）。请与活动监视器核对。\n",last[15]/1024,last[3]/1024,100*last[15]/last[3]
        if(numeric(win)&&win>0)printf "Windows 参考 %.2f GiB    本次末值差 %+.2f GiB（两系统统计口径不同）\n",win/1024,(last[15]-win)/1024
    } else print "缺少有效页计数，跳过整机占用估算。"
    if(n==1){
        printf "交换已用 %s MiB    联动 %s MiB    压缩器 %s MiB\n",fmt(last[5]),fmt(last[6]),fmt(last[7])
        printf "文件后备页 %s MiB    WindowServer RSS %s MiB\n",fmt(last[8]),fmt(last[12])
        print "单次读数无法判断换页趋势。卡顿时建议运行持续采样。"
    } else {
        print "指标                  开始 → 结束（MiB）"
        print "交换已用             " point(5)
        print "联动内存             " point(6)
        print "压缩器实际占用       " point(7)
        print "文件后备页           " point(8)
        print "WindowServer RSS     " point(12)
        printf "区间计数差    换入 %s    换出 %s    页移出 %s\n",delta(9),delta(10),delta(11)
    }
    if(nc)printf "WindowServer CPU 样本均值 %.1f%%（ps 口径，100%% 约一颗逻辑核心）\n",cpu/nc
    if(levels["CRITICAL"]>0 || levels["WARN"]>0){
        print "检测到内存压力。先保存工作，按应用驻留量检查浏览器、聊天应用或虚拟机。"
        print "一次只减一项，比较压力和新增换出。避免直接结束系统进程。"
    } else if (levels["UNKNOWN"]){
        print "部分压力值不可用。请在活动监视器的“内存”页核对压力颜色。"
    } else if(n>1 && numeric(delta(10)) && (delta(10)+0)>0){
        print "采样时压力正常，但期间有新增换出。请在卡顿时延长观察，检查变化是否持续。"
    } else if(n>1 && !numeric(delta(10))){
        print "当前压力采样正常，但换出趋势不可判断。请延长观察并对照活动监视器。"
    } else {
        print "本次未观察到压力警告。内存占用比例本身不能判断是否需要释放。"
    }
    if(n>1&&nc>=2&&cpu/nc>=40)print "WindowServer 的 CPU 较活跃。可单独比较暂停视频或屏幕共享前后的负载。"
    if(n>1&&numeric(first[6])&&numeric(last[6])&&last[6]-first[6]>512)
        print "联动内存在本段增长超过 512 MiB。请在等长空闲段复测；这个提示本身不能定位驱动。"
}
