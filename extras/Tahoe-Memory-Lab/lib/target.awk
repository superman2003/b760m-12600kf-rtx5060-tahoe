# Interpret the requested 40% working-set target conservatively.
# Input is per-stage statistics plus an in-memory continuity flag.
BEGIN { FS="\t" }
$1=="sample"{next}
{
    # Check the entire interval for intervening swap-outs and pressure, even in gaps.
    if($4!="NORMAL" || $10!~/^[0-9]+$/)unstable=1
    if(!total)sw=$10
    if($10!=sw)unstable=1
    total++
    if(NF!=16||$3!~/^[0-9]+$/||$3+0<=0||$15!~/^[0-9]+([.][0-9]+)?$/||$15+0>$3+0||$14!~/^[0-9]+$/){bad++;next}
    if(!ram){ram=$3;unit=$14}
    if(ram!=$3||unit!=$14)bad++
    if(FILENAME!=ARGV[ARGC-1]){ prior[FILENAME]++;next }
    n++
    pct=100*$15/$3
    sum+=pct; used+=$15
    if(pct>=40)overs++
    if($4!="NORMAL")press++
    if($10!~/^[0-9]+$/)noSwap=1
    else if(n==1)swap0=$10
    else if($10!=swap0)swapChanged=1
}
END{
    if(bad||n<2){print "未取得足够的可比样本，跳过 40% 判定。";exit}
    printf "40%% 参考线 %.2f GiB    复测段均值 %.2f GiB（%.1f%%）\n",ram*0.4/1024,used/n/1024,sum/n
    if(ARGC>2 && (n!=prior[ARGV[1]] || n!=prior[ARGV[2]])){print "样本长度不一致，不判定。";exit}
    if(stable!="yes"){
        print "不可判定：未在所有采样点确认微信、QQ 和 ChatGPT 的三个主进程保持不变。"
    }else if(overs){
        printf "三款应用均保持运行。%d/%d 次估算达到或超过 40%%，本次未达到目标。\n",overs,n
        if(used/n>=ram*0.4)printf "复测段平均值距离参考线约 %.2f GiB。\n",(used/n-ram*0.4)/1024
    }else if(press||noSwap||swapChanged||unstable){
        print "三款应用仍在运行，复测段占用均低于 40%，但压力或换出仍需复核，本次不判定达标。"
    }else print "本次达标：三款主进程在采样点保持不变，复测段占用均低于 40%，压力正常且未见新增换出。"
    print "该估算仅用于相同负载下比较。进程存在不代表账号一定在线，请核对消息接收和活动监视器。"
}
