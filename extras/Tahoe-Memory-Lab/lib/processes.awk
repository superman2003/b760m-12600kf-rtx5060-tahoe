# Only fixed labels leave this parser. Never write argv, paths or a list of PIDs.
BEGIN { OFS="\t" }
function group(p,    s){
    s=tolower(p)
    if(s ~ /(^|\/)windowserver$/)return "WindowServer"
    if(s ~ /skydive[.]app\/|(^|\/)skydive$/)return "Skydive"
    if(s ~ /(^|\/)(chatgpt|codex)([.]app\/|$)/)return "ChatGPT-Codex"
    if(s ~ /(^|\/)(mdworker(_shared)?|mds(_stores)?|corespotlightd)$/)return "Spotlight"
    if(s ~ /(^|\/)(vtdecoderxpcservice|vtencoderxpcservice|videotoolbox|screencapturekit|replayd|screencaptureagent)$/)return "Media"
    if(s ~ /(safari[.]app\/|\/safari$|com[.]apple[.]webkit[.])/)return "Safari-WebKit"
    if(s ~ /google chrome([.]app\/| helper|$)/)return "Chrome"
    if(s ~ /microsoft edge([.]app\/| helper|$)/)return "Edge"
    if(s ~ /firefox([.]app\/|$)/)return "Firefox"
    if(s ~ /wechat([.]app\/|appex|$)|weixin([.]app\/|$)|wechatappex|wechatwebdevtools/)return "WeChat"
    if(s ~ /(^|\/)qq([.]app\/| helper|$)/)return "QQ"
    if(s ~ /(^|\/)(code|visual studio code|cursor|xcode)([.]app\/| helper|$)/)return "Editor"
    if(s ~ /(discord|spotify|slack|microsoft teams)([.]app\/| helper|$)/)return "Media-Chat"
    if(s ~ /(^|\/)(docker|orbstack|virtualbox|parallels|vmware|com[.]apple[.]virtualization)/)return "Virtualization"
    if(s ~ /(^|\/)(clash verge|clash-verge|mihomo|flclash|heliport|verge-mihomo)([.]app\/|$)/)return "Network"
    return "Other-largest"
}
$1~/^[0-9]+$/ && $2~/^[0-9]+$/ && $3~/^[0-9]+$/ && $4~/^[0-9]+([.][0-9]+)?$/ && NF>=5{
    uid=$2; rss=$3; cpu=$4
    path=$0
    for(i=1;i<=4;i++)sub(/^[[:space:]]*[^[:space:]]+[[:space:]]+/,"",path)
    sub(/[[:space:]]+$/,"",path)
    if(uid==me && state!=""){
        if(path ~ /(^|\/)(WeChat|Weixin)$/) wechat=$1
        if(path ~ /(^|\/)QQ$/) qq=$1
        if(path ~ /(^|\/)(ChatGPT|Codex)$/) chat=$1
    }
    k=group(path)
    if(k=="Other-largest"){
        if(uid!=me || rss+0<=bytes[k]+0)next
        bytes[k]=rss; cpus[k]=cpu; counts[k]=1
    } else {
        bytes[k]+=rss; cpus[k]+=cpu; counts[k]++
    }
}
END {
    # PIDs live only in the private temporary directory, to detect restarts.
    if (state!="")printf "%d %d %d\n",wechat,qq,chat > state
    for(k in counts) printf "%s\t%.2f\t%d\t%.1f\n",k,bytes[k]/1024,counts[k],cpus[k]
}
