$ErrorActionPreference = 'Stop'
$sessionIdOfCaller = (Get-Process -Id $PID).SessionId
function Get-ApplicationMeasurements {
    # No command lines, account names, app data or window titles.
    $apps = @(Get-CimInstance Win32_Process -Filter "SessionId=$sessionIdOfCaller" -Property Name,ProcessId,ParentProcessId,ExecutablePath,SessionId)
    $counters = @{}
    Get-CimInstance -ClassName Win32_PerfRawData_PerfProc_Process -Property IDProcess,WorkingSet,WorkingSetPrivate | ForEach-Object {
        $counters[[int]$_.IDProcess] = $_
    }
    $os = Get-CimInstance Win32_OperatingSystem
    $out = [ordered]@{
        Used = [int][Math]::Round(([long]$os.TotalVisibleMemorySize - [long]$os.FreePhysicalMemory) / 1024)
        Total = [int][Math]::Round([long]$os.TotalVisibleMemorySize / 1024)
    }
    $owner = @{}
    foreach ($p in $apps) {
        $key = switch -Regex ($p.Name) {
            '^(WeChat|Weixin|WeChatAppEx|WeixinAppEx|WeChatPlayer|WeixinPlayer)\.exe$' { 'WeChat'; break }
            '^(QQ|QQEX|QQNT)\.exe$' { 'QQ'; break }
            '^ChatGPT\.exe$' { 'ChatGPT'; break }
            '^dwm\.exe$' { 'DWM'; break }
            default { '' }
        }
        if ($key) { $owner[[int]$p.ProcessId] = $key }
    }
    foreach ($round in 1..4) {
        foreach ($p in $apps) {
            $parentName = $owner[[int]$p.ParentProcessId]
            if (!$parentName -or $owner.ContainsKey([int]$p.ProcessId) -or $parentName -eq 'DWM') { continue }
            if ($p.Name -eq 'crashpad_handler.exe' -or
                ($parentName -eq 'ChatGPT' -and $p.ExecutablePath -match '\\OpenAI\.(Codex|ChatGPT)_[^\\]+\\app\\') -or
                ($parentName -eq 'WeChat' -and $p.ExecutablePath -match '\\(Weixin|WeChat|RadiumWMPF)\\') -or
                ($parentName -eq 'QQ' -and $p.ExecutablePath -match '\\(QQ|QQNT)\\')) {
                $owner[[int]$p.ProcessId] = $parentName
            }
        }
    }
    foreach ($name in @('WeChat','QQ','ChatGPT','DWM')) {
        $ids = @($owner.Keys | Where-Object { $owner[$_] -eq $name })
        $missing = 0; $rss = [long]0; $privateWS = [long]0
        foreach ($procId in $ids) {
            $obj=$counters[$procId]
            if (!$obj -or $null -eq $obj.WorkingSet -or $null -eq $obj.WorkingSetPrivate) { $missing++; continue }
            $rss += [long]$obj.WorkingSet
            $privateWS += [long]$obj.WorkingSetPrivate
        }
        $main = $name
        if ($name -eq 'WeChat') { $main='(WeChat|Weixin)' }
        if ($name -eq 'QQ') { $main='(QQ|QQNT)' }
        $live=@($apps | Where-Object {$_.Name -match "^$main\.exe$" -and $owner[[int]$_.ParentProcessId] -ne $name} | ForEach-Object {$_.ProcessId} |Sort-Object)
        $out[$name+'Main'] = ($live -join ',')
        $out[$name+'Count'] = $ids.Count
        $out[$name+'WS'] = $null
        $out[$name+'Private'] = $null
        if ($live.Count -ge 1 -and !$missing -and $rss -gt 0 -and $rss -ge $privateWS) {
            $out[$name+'WS'] = [math]::Round($rss/1MB,1)
            $out[$name+'Private'] = [math]::Round($privateWS/1MB,1)
        }
    }
    return [pscustomobject]$out
}
function Get-ReferenceSeries {
    $watch=[Diagnostics.Stopwatch]::StartNew()
    for ($i=0; $i -lt 7; $i++) {
        $offset = [int](5000*$i-$watch.ElapsedMilliseconds)
        if ($offset -gt 0) { Start-Sleep -Milliseconds $offset }
        $sample=Get-ApplicationMeasurements
        if ($sample.Used -le 0 -or $sample.Total -le 0 -or $sample.Used -gt $sample.Total) {throw 'Invalid memory counters.'}
        $sample
    }
}
'Sampling active applications for about 30 seconds. Keep the same workload.'
$samples = @(Get-ReferenceSeries)

$folder = Join-Path $PSScriptRoot 'private'
if (!(Test-Path -LiteralPath $folder)) { [void][IO.Directory]::CreateDirectory($folder) }
$dir = Get-Item -LiteralPath $folder -Force
if (!$dir.PSIsContainer -or $dir.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint)) {throw 'Invalid private directory.'}
$destination=Join-Path $folder 'windows-mib'
$appFile=Join-Path $folder 'windows-apps.tsv'
foreach ($file in @($appFile,$destination)) {
    if (!(Test-Path -LiteralPath $file)) {continue}
    $previous = Get-Item -LiteralPath $file -Force
    if ($previous.PSIsContainer -or $previous.Attributes.HasFlag([IO.FileAttributes]::ReparsePoint) -or $previous.Length -gt 1024) {
        throw 'Unexpected reference file.'
    }
    $existing=[IO.File]::ReadAllText($file).Trim()
    if (($file -eq $destination -and $existing -notmatch '^[0-9]+ [0-9]+$') -or
        ($file -eq $appFile -and !$existing.StartsWith("group`tcount`tws_mib`tprivate_ws_mib"))) {throw 'Existing file is not a reference.'}
}
function Get-MeanMiB([string]$key) {
    return [long][math]::Round(($samples | Measure-Object -Property $key -Average).Average)
}
$used=Get-MeanMiB 'Used'
$total=Get-MeanMiB 'Total'
$lines=@("group`tcount`tws_mib`tprivate_ws_mib")
foreach($key in 'WeChat','QQ','ChatGPT','DWM'){
    $seen=@($samples | Select-Object -ExpandProperty ($key+'Main') -Unique)
    $count=Get-MeanMiB ($key+'Count')
    $complete=@($samples | Where-Object { $null -ne $_.($key+'WS') -and $null -ne $_.($key+'Private') }).Count
    if ($complete -eq $samples.Count -and $seen.Count -eq 1 -and $seen[0]){
        $ws=Get-MeanMiB ($key+'WS')
        $private=Get-MeanMiB ($key+'Private')
        $lines+=(@($key,$count,$ws,$private) -join [char]9)
    } else {
        $lines+=(@($key,'NA','NA','NA') -join [char]9)
    }
}
# Publish only labels and rounded metrics. No PIDs, app paths, window text or account data.
[IO.File]::WriteAllText($appFile,(($lines -join [char]10)+[char]10),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText($destination,("$used $total"+[char]10),[Text.UTF8Encoding]::new($false))
"Windows reference   {0:N2} GiB in use, {1:N2} GiB visible   {2:N1}%" -f ($used/1024),($total/1024),(100*$used/$total)
$lines
'Only the aggregate counters in private/ are kept. NA means missing or unstable.'
