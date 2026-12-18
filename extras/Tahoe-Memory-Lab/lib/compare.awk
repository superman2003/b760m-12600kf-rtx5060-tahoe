BEGIN { FS="\t" }
function valid(x){return x ~ /^[0-9]+([.][0-9]+)?$/}
function item(x,k){
    if(total[x,k]!=nn[x]||!nn[x])return "未知"
    return sprintf("%.1f",sums[x,k]/total[x,k])
}
function change(a,b) {return valid(a)&&valid(b)?sprintf("%+.1f",b-a):"未知"}
function fact(x){
    if(nn[x]<2 || bad[x] || finish[x]<=start[x])return "未知"
    return sprintf("%.1f",diff[x]*60/(finish[x]-start[x]))
}
$1=="sample" { next }
{
    x=(FILENAME==ARGV[1]?1:2)
    if(NF!=16||!valid($1)||!valid($2)||!valid($3)||!valid($14)){error=1;next}
    if(!nn[x]){ start[x]=$2; ram[x]=$3; size[x]=$14 }
    if(!valid($10))bad[x]=1
    if(nn[x]){
        if($10+0<previous[x]+0)bad[x]=1
        if($2+0<finish[x]+0 || $3!=ram[x] || $14!=size[x])error=1
        diff[x]+=$10-previous[x]
    }
    previous[x]=$10; finish[x]=$2; nn[x]++
    if($4=="WARN"||$4=="CRITICAL")alerts[x]++
    if($4=="UNKNOWN")unknown[x]++
    for(k=5;k<=16;k++)if(valid($k)){sums[x,k]+=$k;total[x,k]++}
}
END{
    if(error||!nn[1]||!nn[2]||ram[1]!=ram[2]||size[1]!=size[2]){
        print "两组采样不完整或硬件口径不同，跳过对照。" > "/dev/stderr";exit 3
    }
    print "\n前后对照（前段 → 后段）"
    printf "警告或严重次数    %d/%d → %d/%d，未知 %d → %d\n", alerts[1],nn[1],alerts[2],nn[2],unknown[1],unknown[2]
    printf "换出计数每分钟    %s → %s\n",fact(1),fact(2)
    if(total[1,15]==nn[1] && total[2,15]==nn[2]){
        ma=sums[1,15]/nn[1]/1024;mb=sums[2,15]/nn[2]/1024
        printf "整机估算均值    %.2f → %.2f GiB    变化 %+.2f GiB\n",ma,mb,mb-ma
        if(valid(win)&&win>0)printf "与 Windows 参考 %.2f GiB 比较    %+.2f → %+.2f GiB\n",win/1024,ma-win/1024,mb-win/1024
    }else print "估算数据不完整，跳过整机差值。"
    labels[16]="应用内存估算";labels[5]="交换已用"; labels[6]="联动内存"; labels[7]="压缩器";labels[12]="WindowServer RSS";labels[13]="WindowServer CPU"
    for(k=5;k<=16;k++)if(k in labels){
        a=item(1,k);b=item(2,k)
        printf "%s 均值    %s → %s    差值 %s %s\n",labels[k],a,b,change(a,b),(k==13?"个百分点":"MiB")
    }
    print "差值是后段减前段。优先看压力、换出速度和实际卡顿，已分配的交换空间可能延迟回落。"
}
