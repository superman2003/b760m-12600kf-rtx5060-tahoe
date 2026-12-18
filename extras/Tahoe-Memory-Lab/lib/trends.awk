# Group-level observations, not an allocator or a memory leak detector.
BEGIN { FS="\t" }
$1!=stage || NF!=6 { next }
{
    k=$3
    if(k=="Other-largest")next
    if(!seen[k]){ first[k]=$4; previous[k]=$4; first_n[k]=$2 }
    else if($4-previous[k]>0) ups[k]++
    if($4>peak[k])peak[k]=$4
    last[k]=$4;previous[k]=$4
    seen[k]++; last_n[k]=$2
}
END {
    for(k in seen){
        if(first_n[k]!=1 || last_n[k]!=samples || seen[k]!=samples || samples<2)continue
        d=last[k]-first[k]
        if(d>maxup){ maxup=d;upgroup=k }
        if(d<maxdown){ maxdown=d;down=k }
    }
    if(maxup>0)printf "全程可见的分类中，RSS 增幅最大的是 %s（%+.1f MiB，%d/%d 段上升）。\n",upgroup,maxup,ups[upgroup],samples-1
    if(maxdown<0)printf "全程可见的分类中，RSS 降幅最大的是 %s（%+.1f MiB）。\n",down,maxdown
    if(maxup>0 || maxdown<0)print "进程数量变化也会改变分类总量。请在相同负载下重复比较。"
}
