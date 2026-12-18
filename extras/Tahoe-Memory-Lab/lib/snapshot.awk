# One snapshot of vm_stat, sysctl and a reduced process summary.
# Data from the operating system may be partial. A missing value is never a zero.
BEGIN { FS=":"; OFS="\t" }
function clean(s) {
    sub(/^[[:space:]]+/,"",s); sub(/[[:space:]]+$/,"",s)
    return s
}
function integer(s) { return s ~ /^[0-9]+$/ }
function page_mib(name) {
    if (!(name in pages)) return "NA"
    return sprintf("%.2f",pages[name]*pagesize/1048576)
}
function counter(name) {
    if (!(name in pages)) return "NA"
    return sprintf("%.0f",pages[name])
}
function fmt(n) { return (n == "" || n == "NA") ? "NA" : sprintf("%.2f",n) }
function swap_mib(line,    n,i,s,a,u,v) {
    gsub(/=/," ",line); n=split(line,a,/[[:space:]]+/)
    for(i=1;i<n;i++) if(a[i]=="used"){
        s=toupper(a[i+1]); sub(/B$/,"",s)
        if(s !~ /^[0-9]+([.][0-9]+)?[KMGT]?$/) return "NA"
        u=substr(s,length(s)); v=s+0
        if(u=="G") return v*1024
        if(u=="M") return v
        if(u=="K") return v/1024
        if(u=="T") return v*1048576
        return v/1048576
    }
    return "NA"
}
/page size of [0-9]+ bytes/ {
    line=$0;sub(/^.*page size of /,"",line);sub(/ bytes.*/,"",line)
    pagesize=line+0;next
}
$1=="ram" { ram=clean($2);next }
$1=="pressure" {
    p=clean($2)
    pressure=(p=="1"?"NORMAL":p=="2"?"WARN":p=="4"?"CRITICAL":"UNKNOWN")
    next
}
$1=="swap" { swapped=swap_mib($0);next }
$1=="ws" { if($2 ~ /^[0-9.]+$/)ws=$2; if($3 ~ /^[0-9.]+$/)cpu=$3;next }
NF==2 {
    key=clean($1);val=clean($2);sub(/[.]$/,"",val)
    if(integer(val))pages[key]=val
}
END {
    if(!integer(ram)||ram+0<=0||pagesize<1024||pagesize>65536||
       !("Pages wired down" in pages)||!("Pages occupied by compressor" in pages)){
        print "采样失败，无法读到物理内存、页大小或必要的页计数。" > "/dev/stderr"
        exit 3
    }
    if(!pressure)pressure="UNKNOWN"
    # Anonymous pages approximate internal VM usage. The remaining columns are reported separately.
    used="NA"; app="NA"
    if(("Anonymous pages" in pages)&&("Pages purgeable" in pages)){
        appPages=pages["Anonymous pages"]-pages["Pages purgeable"]
        workPages=appPages+pages["Pages wired down"]+pages["Pages occupied by compressor"]
        if(appPages>=0 && workPages*pagesize<=ram+0){
            app=sprintf("%.2f",appPages*pagesize/1048576)
            used=sprintf("%.2f",workPages*pagesize/1048576)
        }
    }
    print num,secs,sprintf("%.0f",ram/1048576),pressure,fmt(swapped),page_mib("Pages wired down"),page_mib("Pages occupied by compressor"),page_mib("File-backed pages"),counter("Swapins"),counter("Swapouts"),counter("Pageouts"),fmt(ws),fmt(cpu),pagesize,used,app
}
