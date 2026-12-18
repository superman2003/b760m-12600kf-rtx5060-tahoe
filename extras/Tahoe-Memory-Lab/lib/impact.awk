# Show signed deltas. A drop after a notification alone does not establish cause.
BEGIN { FS="\t" }
function num(v){return v ~ /^[0-9]+([.][0-9]+)?$/}
function mean(g){return total[g]/count[g]}
function gib(v){return sprintf("%.2f",v/1024)}
$1=="sample" {next}
{
    g=(FILENAME==ARGV[1]?1:(FILENAME==ARGV[2]?2:3))
    if(NF!=16||!num($3)||$3+0<=0||!num($15)||$15+0>$3+0||!num($14)){invalid=1;next}
    if(!ram){ram=$3;size=$14}
    if($3!=ram||$14!=size)invalid=1
    if(!num($10))incomplete=1
    else if(!rows)sw=$10
    else if($10+0!=sw+0)changed=1
    if($4!="NORMAL")stress=1
    if(!count[g]||$15+0<lo[g])lo[g]=$15+0
    if(!count[g]||$15+0>hi[g])hi[g]=$15+0
    total[g]+=$15;count[g]++;rows++
}
END{
    print "\n三段对照    A 原负载    B 通知后    C 稍后复测"
    if(invalid || count[1]<2 || count[1]!=count[2] || count[1]!=count[3]){
        print "数据不完整或采样口径有变化，不判断回收效果。";exit
    }
    a=mean(1);b=mean(2);c=mean(3)
    printf "内存估算均值    %s → %s → %s GiB\n",gib(a),gib(b),gib(c)
    printf "相对 A    B %+.1f MiB    C %+.1f MiB\n",b-a,c-a
    if(num(win)&&win>0)printf "C 段比 Windows 参考值高低    %+.2f GiB\n",(c-win)/1024
    margin=hi[1]-lo[1];if(margin<64)margin=64
    printf "观察门槛 %.1f MiB，取基线极差与 64 MiB 的较大值，属于经验值。\n",margin
    if(stable!="yes"){
        print "未确认三款应用在所有采样点保持同一主进程，不能据此判断三款常驻时的改善。"
    }else if(incomplete||changed||stress){
        print "期间出现压力、换出变化或读数缺失。内存减少可能来自换页，不能认定有效回收。"
    }else if(a-b>margin && a-c>margin){
        printf "B、C 两段均低于基线。复测时观察到低 %.1f MiB，长期是否维持仍需看日常负载。\n",a-c
    }else if(a-b>margin){
        print "B 段短暂下降，C 段已回升或回到波动范围内。没有观察到持续下降。"
    }else if(a-c>margin){
        print "只在 C 段观察到下降，尚无法区分缓存变化和普通工作量波动。"
    }else if(c-a>margin){
        print "C 段内存反而较高。请勿循环发送通知。"
    }else{
        print "未观察到超出基线波动的持续下降。请勿循环发送通知。"
    }
}
