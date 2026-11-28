@echo off
setlocal EnableDelayedExpansion

REM GdUnit4 wrapper that resolves a *partial* test target to one or more suites.
REM Accepted argument forms (all equivalent for the same file):
REM   .\run_tests_gdunit_custom.bat Systems/Items/test_pierce_stat.gd
REM   .\run_tests_gdunit_custom.bat test_pierce_stat.gd
REM   .\run_tests_gdunit_custom.bat test_pierce_stat
REM   .\run_tests_gdunit_custom.bat pierce_stat
REM An optional 2nd argument overrides the run timeout in seconds
REM (default: TIMEOUT_BASE for the first suite + TIMEOUT_PER_EXTRA for every
REM  additional suite, so a hung suite is killed after a bounded wait).
REM Resolution rules (case-insensitive, forward/backslash agnostic, .gd optional):
REM   1. no argument            -> every suite under res://test
REM   2. existing path          -> that file or directory (res://test/<arg>)
REM   3. fuzzy match            -> every res://test/test_*.gd whose path
REM                                  (without extension) contains <arg>
REM One Godot execution is logged to LOG_FILE under a timeout guard; afterwards
REM only a short tail / failure index goes to console.
REM NOTE: the Godot exit code is parsed from the log's "Exit code: N" line, NOT from
REM the process handle - Start-Process ExitCode is unreliable here (reads back empty
REM on this machine's PowerShell 5.1), so the run step only distinguishes OK vs 124.
REM To see other arguments \addons\gdUnit4\src\core\runners\GdUnitTestCIRunner.gd  

set "GODOT_BIN=F:\programs\Godot_v4.6.1-stable_win64\Godot_v4.6.1-stable_win64.exe"
REM Fixed time step, uncapped frame rate: each frame advances exactly 1/60 s of
REM game time and renders as fast as the machine can, so simulate_frames() and
REM create_timer() waits no longer cost real seconds. 60 is the rate the suites
REM really ran at under vsync, which their frame budgets were tuned against. See
REM docs/systems/testing_speed.md before changing it. Set GODOT_SPEED_ARGS in
REM the environment to override (an empty value is not an override).
if not defined GODOT_SPEED_ARGS set "GODOT_SPEED_ARGS=--fixed-fps 60 --disable-vsync --max-fps 0"
set "TEST_ROOT=res://test"
set "TEST_ROOT_FS=test"
set "TIMEOUT_BASE=10"
set "TIMEOUT_PER_EXTRA=3"
set "TIMEOUT_SECONDS=%TIMEOUT_BASE%"
set "LOG_FILE=.gdunit.log"
set "ARGS_FILE=.gdunit_args.txt"

REM NOTE: the target resolution below uses goto labels instead of an if/else block,
REM because cmd.exe loses the exit code of "exit /b" inside a parenthesised block.

if "%~1"=="" goto no_arg

if exist "%ARGS_FILE%" del /q "%ARGS_FILE%"
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
      "$rootFs = '%TEST_ROOT_FS%'; $arg = '%~1'; $out = '%ARGS_FILE%';" ^
      "$targets = @();" ^
      "if (Test-Path $rootFs) {" ^
      "  $rootAbs = (Resolve-Path $rootFs).Path;" ^
      "  $p = ($arg -replace '\\','/') -replace '\.gd$','';" ^
      "  $direct = Join-Path $rootFs $p;" ^
      "  if (Test-Path -LiteralPath $direct) {" ^
      "    $targets = @(('res://test/' + $p));" ^
      "  } else {" ^
      "    $pEsc = $p.Replace('`','``').Replace('*','`*').Replace('?','`?').Replace('[','`[').Replace(']','`]');" ^
      "    foreach ($f in (Get-ChildItem -LiteralPath $rootFs -Recurse -File -Filter 'test_*.gd' | Sort-Object FullName)) {" ^
      "      $rel = $f.FullName.Substring($rootAbs.Length + 1).Replace('\','/');" ^
      "      $noExt = $rel.Substring(0, $rel.Length - 3);" ^
      "      if ($noExt -like ('*' + $pEsc + '*')) { $targets += ('res://test/' + $rel) }" ^
      "    }" ^
      "  }" ^
      "}" ^
      "if ($targets.Count -eq 0) { Write-Host ('No test suite matched: ' + $arg) -ForegroundColor Red; exit 1 }" ^
      "Write-Host ('Matched ' + $targets.Count + ' test target(s) for: ' + $arg);" ^
      "foreach ($t in $targets) { Write-Host ('  ' + $t) };" ^
      "$lines = @(); foreach ($t in $targets) { $lines += ('-a ""' + $t + '""') };" ^
      "Set-Content -LiteralPath $out -Value $lines -Encoding ASCII"
if errorlevel 1 goto no_match

set "TEST_TARGET=%~1 ^(resolved to the suites listed above^)"
set "GODOT_TEST_ARGS="
for /f "usebackq delims=" %%L in ("%ARGS_FILE%") do set "GODOT_TEST_ARGS=!GODOT_TEST_ARGS! %%L"
for /f %%N in ('type "%ARGS_FILE%" ^| find /c /v ""') do set "TARGET_COUNT=%%N"
del /q "%ARGS_FILE%"
goto timeout_pick

:no_arg
set "TEST_TARGET=%TEST_ROOT% ^(all suites^)"
set "GODOT_TEST_ARGS=-a ""%TEST_ROOT%"""
set "TARGET_COUNT=0"
for /f %%N in ('dir /b /s "%TEST_ROOT_FS%\test_*.gd" 2^>nul ^| find /c /v ""') do set "TARGET_COUNT=%%N"

:timeout_pick
REM an optional 2nd argument overrides the timeout in seconds
if not "%~2"=="" set "TIMEOUT_SECONDS=%~2"
if not "%~2"=="" goto ready
REM first suite gets TIMEOUT_BASE, every further suite adds TIMEOUT_PER_EXTRA
set /a TIMEOUT_SECONDS=%TIMEOUT_BASE% + ( %TARGET_COUNT% - 1 ) * %TIMEOUT_PER_EXTRA%
if %TIMEOUT_SECONDS% LSS 1 set "TIMEOUT_SECONDS=1"
goto ready

:no_match
echo.
echo No test suite matched "%~1".
echo Use a full path, a file name, or any part of it ^(e.g. pierce_stat^).
echo.
exit /b 2

:ready
echo ========================================
echo Test Runner
echo Target: %TEST_TARGET%
echo Suites: %TARGET_COUNT%
echo Timeout: %TIMEOUT_SECONDS%s ^(10 base + 3 per extra suite^)
echo Log: %LOG_FILE%
echo ========================================

echo Running tests, logging to file...

REM stdin is redirected from nul on purpose: a script error makes Godot drop into
REM its "debug>" REPL, and with a live console it waits for input forever while
REM spamming the log. With stdin closed the break aborts immediately - but the
REM REPL still re-breaks on every re-run of the failing statement, so the log
REM grows forever at full speed until the wall-clock timeout above fires. The
REM stall watchdog below catches that much earlier: while the run is alive it
REM polls the log and kills the process as soon as the tail of the file is the
REM same block of lines repeated three times in a row, twice in a row (so a
REM one-off coincidence cannot trip it). Exit code 125 = stalled loop.
powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$cmd = '""%GODOT_BIN%"" --path . %GODOT_SPEED_ARGS% -s -d res://addons/gdUnit4/bin/GdUnitCmdTool.gd -c !GODOT_TEST_ARGS! < nul > ""%LOG_FILE%"" 2>&1';" ^
  "$log = '%LOG_FILE%'; $timeoutMs = %TIMEOUT_SECONDS% * 1000;" ^
  "$esc = [char]27;" ^
  "function Get-Tail([int]$max) { try { $raw = @(Get-Content -LiteralPath $log -Tail $max -ErrorAction Stop) } catch { return @() }; $out = @(); foreach ($l in $raw) { $c = ($l -replace ($esc + '\[[0-9;]*[mG]'), '').Trim(); if ($c -ne '') { $out += $c } }; return $out };" ^
  "function Get-RepeatPeriod($lines) { $n = $lines.Count; if ($n -lt 6) { return 0 }; $maxP = [Math]::Min(20, [int][Math]::Floor($n / 3)); for ($p = $maxP; $p -ge 2; $p--) { $s = $n - 3 * $p; $ok = $true; for ($k = 1; $k -le 2 -and $ok; $k++) { for ($j = 0; $j -lt $p; $j++) { if ($lines[$s + $j] -cne $lines[$s + $k * $p + $j]) { $ok = $false; break } } }; if ($ok) { return $p } }; return 0 };" ^
  "$p = Start-Process -FilePath 'cmd.exe' -ArgumentList '/c', $cmd -NoNewWindow -PassThru;" ^
  "$deadline = (Get-Date).AddMilliseconds($timeoutMs); $hits = 0; $prev = -1;" ^
  "while (-not $p.HasExited -and (Get-Date) -lt $deadline) {" ^
  "    Start-Sleep -Milliseconds 500;" ^
  "    if ($p.HasExited) { break }" ^
  "    $lines = Get-Tail 60; $count = $lines.Count;" ^
  "    if ($count -eq $prev) { continue }" ^
  "    $prev = $count;" ^
  "    $period = Get-RepeatPeriod $lines;" ^
  "    if ($period -ge 2) { $hits++ } else { $hits = 0 }" ^
  "    if ($hits -ge 2) {" ^
  "        Write-Host ''; Write-Host ('TEST STALL - the log repeats a ' + $period + '-line block; the run is stuck in a loop.');" ^
  "        taskkill /PID $p.Id /T /F | Out-Null;" ^
  "        exit 125;" ^
  "    }" ^
  "}" ^
  "if (-not $p.HasExited) {" ^
  "    Write-Host ''; Write-Host 'TEST TIMEOUT - process exceeded %TIMEOUT_SECONDS% seconds!' -ForegroundColor Red;" ^
  "    taskkill /PID $p.Id /T /F | Out-Null;" ^
  "    exit 124;" ^
  "}" ^
  "exit 0"

set "TEST_EXIT_CODE=%ERRORLEVEL%"

if %TEST_EXIT_CODE% EQU 124 (
    echo.
    echo ========================================
    echo TESTS TIMED OUT
    echo ========================================
    echo.
    echo The test process was killed after %TIMEOUT_SECONDS% seconds.
    echo --- Last 30 lines of %LOG_FILE% ---
    powershell -NoProfile -ExecutionPolicy Bypass -Command "if (Test-Path '%LOG_FILE%') { Get-Content '%LOG_FILE%' | Select-Object -Last 30 | ForEach-Object { Write-Host $_ } } else { Write-Host 'No log captured.'; }"
    echo.
    echo Full output was saved to:
    echo %LOG_FILE%
    echo.
    exit /b 124
)

if %TEST_EXIT_CODE% EQU 125 (
    echo.
    echo ========================================
    echo TESTS STALLED - REPEATING LOG OUTPUT
    echo ========================================
    echo.
    echo The tail of %LOG_FILE% is one block of lines repeated over and over,
    echo which is what a script error inside a test looks like: Godot drops into
    echo the "debug>" REPL and re-breaks on every attempt. The process was killed
    echo as soon as the repetition was detected - long before the timeout above.
    echo The first "Debugger Break, Reason:" line below is the real error.
    echo --- Last 20 lines of %LOG_FILE% ---
    powershell -NoProfile -ExecutionPolicy Bypass -Command "if (Test-Path '%LOG_FILE%') { Get-Content '%LOG_FILE%' | Select-Object -Last 20 | ForEach-Object { Write-Host $_ } } else { Write-Host 'No log captured.'; }"
    echo.
    echo Full output was saved to:
    echo %LOG_FILE%
    echo.
    exit /b 125
)

powershell -NoProfile -ExecutionPolicy Bypass -Command ^
  "$log = '%LOG_FILE%';" ^
  "if (-not (Test-Path $log)) { Write-Host ('Log file not found: ' + $log); exit 1; }" ^
  "$lines = @(Get-Content $log);" ^
  "$total = $lines.Count;" ^
  "$esc = [char]27;" ^
  "function StripAnsi([string]$s) { return ($s -replace ($esc + '\[[0-9;]*[mG]'), ''); }" ^
  "$code = 1; $found = $false;" ^
  "for ($i = 0; $i -lt $total; $i++) { $c = StripAnsi($lines[$i]); if ($c -match 'Exit code:\s*(\d+)') { $code = [int]$Matches[1]; $found = $true; } }" ^
  "if (-not $found) { Write-Host 'WARNING: no Exit code marker in log; treating as failure.'; }" ^
  "if ($code -eq 0) {" ^
  "    Write-Host ''; Write-Host '========================================';" ^
  "    Write-Host 'ALL TESTS PASSED';" ^
  "    Write-Host '========================================';" ^
  "    Write-Host ('--- Last 15 lines of ' + $log + ' ---');" ^
  "    $lines | Select-Object -Last 15 | ForEach-Object { Write-Host $_ };" ^
  "    exit 0;" ^
  "}" ^
  "if ($code -eq 101) {" ^
  "    Write-Host ''; Write-Host '========================================';" ^
  "    Write-Host 'ALL TESTS PASSED - with warnings: orphan nodes detected';" ^
  "    Write-Host '========================================';" ^
  "    Write-Host ('--- Last 15 lines of ' + $log + ' ---');" ^
  "    $lines | Select-Object -Last 15 | ForEach-Object { Write-Host $_ };" ^
  "    Write-Host '--- Orphan warnings (max 10) ---';" ^
  "    $o = @(); for ($i = 0; $i -lt $total; $i++) { if ((StripAnsi($lines[$i])) -match 'orphan') { $o += ('LOG:' + ($i + 1) + ': ' + (StripAnsi($lines[$i])).Trim()); } }" ^
  "    $o | Select-Object -Last 10 | ForEach-Object { Write-Host $_ };" ^
  "    exit 101;" ^
  "}" ^
  "Write-Host ''; Write-Host '========================================';" ^
  "Write-Host ('TESTS FAILED - Exit code: ' + $code);" ^
  "Write-Host '========================================';" ^
  "$pat = 'FAILED|ERROR|Expecting:|but was|Abnormal exit|Script errors|Headless mode|Test Session Terminated|No test cases found';" ^
  "$hits = @(); $hitLines = @();" ^
  "for ($i = 0; $i -lt $total; $i++) {" ^
  "    $c = StripAnsi($lines[$i]).Trim();" ^
  "    if ($c -cmatch $pat) {" ^
  "        $t = $c; if ($t.Length -gt 200) { $t = $t.Substring(0, 200); }" ^
  "        $hits += ('LOG:' + ($i + 1) + ': ' + $t);" ^
  "        $hitLines += ($i + 1);" ^
  "        if ($hits.Count -ge 30) { break; }" ^
  "    }" ^
  "}" ^
  "if ($hits.Count -eq 0) { Write-Host 'No FAILED/ERROR markers found; showing tail instead:'; }" ^
  "else { Write-Host '--- Failure index (LOG:line) ---'; $hits | ForEach-Object { Write-Host $_ }; }" ^
  "Write-Host '--- Summary ---';" ^
  "$sum = @(); for ($i = 0; $i -lt $total; $i++) { $c = StripAnsi($lines[$i]); if ($c -match 'Overall Summary:|Statistics:|Executed test suites:|Executed test cases|Total execution time:|Exit code:') { $sum += ('LOG:' + ($i + 1) + ': ' + $c.Trim()); } }" ^
  "$sum | Select-Object -Last 10 | ForEach-Object { Write-Host $_ };" ^
  "if ($hits.Count -eq 0) { $lines | Select-Object -Last 30 | ForEach-Object { Write-Host $_ }; }" ^
  "$n = 0; $lastLn = -1000; foreach ($ln in $hitLines) { if ($n -ge 3) { break; } if (($ln - $lastLn) -lt 25) { continue; } $lastLn = $ln; $n++; $s = $ln - 20; if ($s -lt 1) { $s = 1; } $e = $ln + 5; if ($e -gt $total) { $e = $total; } $skip = $s - 1; $first = $e - $s + 1; Write-Host ('Investigate failure ' + $n + ' (LOG line ' + $ln + '): Get-Content ' + $log + ' | Select-Object -Skip ' + $skip + ' -First ' + $first + '   # lines ' + $s + '..' + $e); }" ^
  "Write-Host ('Full log: ' + $log + ' (' + $total + ' lines)');" ^
  "exit $code"

set "DISPLAY_EXIT_CODE=%ERRORLEVEL%"

exit /b %DISPLAY_EXIT_CODE%
