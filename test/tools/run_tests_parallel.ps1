# Runs every GdUnit4 suite under test/ split across several Godot processes.
# Driven by run_tests_gdunit.bat when it gets no argument; see
# docs/systems/testing_speed.md.
#
# - Suites are dealt to shards by their time in the newest reports, longest
#   first onto the least-loaded shard, so the shards finish close together.
# - Each shard gets its own APPDATA, so user:// is private to it. GdUnit wipes
#   user://tmp after every suite, and the save tests write user:// files; two
#   processes sharing one user:// dir would delete each other's files mid-run.
# - Each shard has its own log and report dir; afterwards the logs are joined
#   into .gdunit.log, so it is still the full warning list of the last run.
# - Same exit codes as the single runners: 0 pass, 101 pass with orphans,
#   124 timeout, 125 stall, otherwise the first failing shard's Godot code.
param(
    [int]$Shards = 3,
    [int]$TimeoutSeconds = 300
)

$godot = 'F:\programs\Godot_v4.6.1-stable_win64\Godot_v4.6.1-stable_win64.exe'
# Set by run_tests_gdunit.bat, which owns the value; see the comment there.
$speedArgs = $env:GODOT_SPEED_ARGS
$esc = [char]27
$sw = [Diagnostics.Stopwatch]::StartNew()

# --- collect suites (a test_*.gd that is not a GdUnitTestSuite is a helper)
$suites = @(Get-ChildItem test -Recurse -Filter 'test_*.gd' |
    Where-Object { Select-String -LiteralPath $_.FullName -Pattern 'extends GdUnitTestSuite' -Quiet } |
    ForEach-Object { 'res://' + ($_.FullName.Substring($PWD.Path.Length + 1) -replace '\\', '/') })

# --- last known time per suite: this runner's own shard reports, or before the
# first parallel run the newest single-runner report
$times = @{}
$reports = @(Get-ChildItem reports -Directory -Filter 'shard*' -ErrorAction SilentlyContinue |
    Get-ChildItem -Recurse -Filter results.xml)
if ($reports.Count -eq 0) {
    $reports = @(Get-ChildItem reports -Recurse -Filter results.xml -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTime | Select-Object -Last 1)
}
$reports | ForEach-Object {
        [xml]$xml = Get-Content -LiteralPath $_.FullName
        foreach ($s in $xml.testsuites.testsuite) { $times["res://$($s.package)/$($s.name).gd"] = [double]$s.time }
    }

# --- deal: longest first onto the least-loaded shard (unknown suites count 1s)
$groups = @(1..$Shards | ForEach-Object { [pscustomobject]@{ Load = 0.0; Suites = [Collections.Generic.List[string]]::new() } })
$suites | Sort-Object { if ($times.ContainsKey($_)) { $times[$_] } else { 1.0 } } -Descending | ForEach-Object {
    $g = $groups | Sort-Object Load | Select-Object -First 1
    $g.Suites.Add($_)
    $g.Load += $(if ($times.ContainsKey($_)) { $times[$_] } else { 1.0 })
}

Write-Host "Parallel test run: $($suites.Count) suites on $Shards shards (timeout ${TimeoutSeconds}s)"

# --- launch
$runs = @()
$oldAppData = $env:APPDATA
for ($i = 0; $i -lt $Shards; $i++) {
    $n = $i + 1
    $log = ".gdunit_shard$n.log"
    $env:APPDATA = Join-Path $PWD ".godot\gdunit_shards\$n"
    New-Item -ItemType Directory -Force $env:APPDATA | Out-Null
    $suiteArgs = ($groups[$i].Suites | ForEach-Object { "-a ""$_""" }) -join ' '
    $cmd = """$godot"" --path . $speedArgs -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd -c -rd reports/shard$n -rc 1 $suiteArgs < nul > ""$log"" 2>&1"
    # Outer quotes: cmd /c strips the first and last quote of a line that holds
    # more than two, which would otherwise eat the exe path's opening quote.
    $p = Start-Process -FilePath 'cmd.exe' -ArgumentList "/c ""$cmd""" -NoNewWindow -PassThru
    $runs += [pscustomobject]@{ N = $n; Log = $log; Proc = $p; Result = $null; Prev = -1; Hits = 0; Expected = [Math]::Round($groups[$i].Load, 1) }
    Write-Host ("  shard {0}: {1} suites, ~{2}s by last report" -f $n, $groups[$i].Suites.Count, $runs[-1].Expected)
}
$env:APPDATA = $oldAppData

function Get-Tail([string]$log, [int]$max) {
    try { $raw = @(Get-Content -LiteralPath $log -Tail $max -ErrorAction Stop) } catch { return @() }
    return @($raw | ForEach-Object { ($_ -replace ($esc + '\[[0-9;]*[mG]'), '').Trim() } | Where-Object { $_ -ne '' })
}

# Same stall test as the single runners: the tail is one block repeated 3x.
function Get-RepeatPeriod($lines) {
    $n = $lines.Count; if ($n -lt 6) { return 0 }
    for ($p = [Math]::Min(20, [int][Math]::Floor($n / 3)); $p -ge 2; $p--) {
        $s = $n - 3 * $p; $ok = $true
        for ($k = 1; $k -le 2 -and $ok; $k++) { for ($j = 0; $j -lt $p; $j++) { if ($lines[$s + $j] -cne $lines[$s + $k * $p + $j]) { $ok = $false; break } } }
        if ($ok) { return $p }
    }
    return 0
}

# --- watch: per shard timeout and stall detection
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while (@($runs | Where-Object { $_.Result -eq $null -and -not $_.Proc.HasExited }).Count -gt 0) {
    Start-Sleep -Milliseconds 500
    foreach ($r in $runs | Where-Object { $_.Result -eq $null -and -not $_.Proc.HasExited }) {
        if ((Get-Date) -gt $deadline) {
            taskkill /PID $r.Proc.Id /T /F | Out-Null; $r.Result = 124; continue
        }
        $lines = Get-Tail $r.Log 60
        if ($lines.Count -eq $r.Prev) { continue }
        $r.Prev = $lines.Count
        if ((Get-RepeatPeriod $lines) -ge 2) { $r.Hits++ } else { $r.Hits = 0 }
        if ($r.Hits -ge 2) { taskkill /PID $r.Proc.Id /T /F | Out-Null; $r.Result = 125 }
    }
}

# --- results
$failPattern = 'FAILED|Abnormal exit|Script errors|Test Session Terminated|No test cases found'
$joined = @(); $failures = @(); $cases = 0
foreach ($r in $runs) {
    $lines = @(Get-Content -LiteralPath $r.Log -ErrorAction SilentlyContinue | ForEach-Object { $_ -replace ($esc + '\[[0-9;]*[mG]'), '' })
    $joined += "==================== shard $($r.N) ($($r.Log)) ===================="
    $joined += $lines
    if ($r.Result -eq $null) {
        $code = $lines | Select-String 'Exit code:\s*(\d+)' | Select-Object -Last 1
        $r.Result = if ($code) { [int]$code.Matches[0].Groups[1].Value } else { 1 }
    }
    $exec = $lines | Select-String 'Executed test cases\s*:\s*\((\d+)' | Select-Object -Last 1
    if ($exec) { $cases += [int]$exec.Matches[0].Groups[1].Value }
    $time = ($lines | Select-String 'Total execution time:\s*(.+)$' | Select-Object -Last 1)
    $failures += @($lines | Select-String $failPattern | ForEach-Object { "shard$($r.N) LOG:$($_.LineNumber): $($_.Line.Trim())" })
    $label = switch ($r.Result) { 0 { 'passed' } 101 { 'passed (orphans)' } 124 { 'TIMEOUT' } 125 { 'STALL - first "Debugger Break" in its log is the error' } default { "failed (exit $($r.Result))" } }
    Write-Host ("  shard {0}: {1}, {2}" -f $r.N, $label, $(if ($time) { $time.Matches[0].Groups[1].Value.Trim() } else { 'no summary' }))
}
$joined | Set-Content -LiteralPath .gdunit.log -Encoding utf8

$codes = @($runs | ForEach-Object { $_.Result })
$exit = 0
foreach ($c in 125, 124) { if ($codes -contains $c) { $exit = $c; break } }
if ($exit -eq 0) { $bad = @($codes | Where-Object { $_ -ne 0 -and $_ -ne 101 }); if ($bad.Count) { $exit = $bad[0] } elseif ($codes -contains 101) { $exit = 101 } }

Write-Host '========================================'
if ($exit -eq 0 -or $exit -eq 101) { Write-Host 'ALL TESTS PASSED' } else { Write-Host "TESTS FAILED - Exit code: $exit" }
Write-Host '========================================'
$failures | Select-Object -First 30 | ForEach-Object { Write-Host $_ }
Write-Host ("Executed test cases: {0}   Wall time: {1:N1}s   Logs: .gdunit.log (joined), .gdunit_shard*.log" -f $cases, $sw.Elapsed.TotalSeconds)
exit $exit
