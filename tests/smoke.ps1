# Runs the built exe against a fake claude in a temporary folder.
# It never signs in, starts Remote Control, changes sleep settings or touches your real shortcuts.
# The font and window color are only added and removed if you do not have them yet.
$ErrorActionPreference = 'Stop'
$exe = Join-Path (Split-Path $PSScriptRoot) 'dist\RemoteSetup.exe'
$root = Join-Path ([IO.Path]::GetTempPath()) ('remote-setup-test-' + [guid]::NewGuid().ToString('N'))
$bin, $desk, $start, $target = 'bin', 'desktop', 'startup', 'my folder' | ForEach-Object { Join-Path $root $_ }
New-Item -ItemType Directory $bin, $desk, $start | Out-Null
$oldPath = $env:PATH
$oldProfile = $env:USERPROFILE
$script:failed = 0

function Test-That([string]$what, [bool]$ok) {
    if ($ok) { "  ok    $what" } else { "  FAIL  $what"; $script:failed++ }
}
function Invoke-Setup([string[]]$answers, [string[]]$options) {
    $all = @('--folder', $target, '--desktop-dir', $desk, '--startup-dir', $start) + $options
    $script:out = ($answers | & $exe $all) -join "`n"
    $script:code = $LASTEXITCODE
}

try {
    # The fake reports "signed in" only after "auth login --claudeai" was called.
    [IO.File]::WriteAllText("$bin\claude.cmd", (@(
        '@echo off'
        'if "%1"=="--version" echo 9.9.9 (fake)'
        'if "%1 %2"=="auth login" echo %*>"%~dp0login.txt"'
        'if "%1 %2"=="auth status" if exist "%~dp0login.txt" (echo {"loggedIn": true, "authMethod": "claude.ai", "email": "secret@example.com"}) else (echo {"loggedIn": false, "authMethod": "none"})'
        'if "%1"=="remote-control" echo ARGS %*'
        'if "%1"=="remote-control" exit /b %FAKE_EXIT%'
        'exit /b 0') -join "`r`n") + "`r`n")
    # The real claude.exe must not win over the fake one, so only Windows folders stay on PATH.
    # The start script also looks in %USERPROFILE%\.local\bin, so that must not be the real profile either.
    $env:USERPROFILE = $root
    $env:PATH = "$bin;$env:windir\System32;$env:windir;$env:windir\System32\WindowsPowerShell\v1.0"
    $seen = cmd /d /c "set `"PATH=%PATH%;%USERPROFILE%\.local\bin`" & call where claude"
    if (@($seen).Count -ne 1 -or $seen -ne "$bin\claude.cmd") { throw "The real claude could be reached, so the tests were not run: $seen" }
    $link = 'Claude Remote Control.lnk'
    $cmd = Join-Path $target 'start-remote.cmd'

    'Declined sign-in'
    Invoke-Setup @('n') @('--skip-sleep', '--skip-style', '--no-start')
    Test-That 'stops with an error code' ($code -eq 1)
    Test-That 'creates nothing' (-not (Test-Path $target))

    'Setup'
    Invoke-Setup @('y', 'y', 'y') @('--skip-sleep', '--skip-style', '--no-start', '--name', 'Test PC')
    Test-That 'succeeds' ($code -eq 0)
    Test-That 'uses the claude.ai sign-in' ((Get-Content "$bin\login.txt") -match 'auth login --claudeai')
    Test-That 'does not show the e-mail address' ($out -notmatch 'secret@example')
    foreach ($f in 'work', 'CLAUDE.md', 'start-remote.cmd', 'remote.ico') { Test-That "creates $f" (Test-Path (Join-Path $target $f)) }
    $shell = New-Object -ComObject WScript.Shell
    foreach ($d in $desk, $start) {
        $s = $shell.CreateShortcut((Join-Path $d $link))
        Test-That "shortcut in $(Split-Path $d -Leaf)" ($s.TargetPath -eq $cmd -and $s.WindowStyle -eq 7 -and $s.IconLocation -like '*remote.ico,0')
    }
    Add-Type -AssemblyName System.Drawing
    $icon = New-Object Drawing.Icon (Join-Path $target 'remote.ico'), 32, 32
    Test-That 'icon can be read' ($icon.Width -eq 32)
    $icon.Dispose()

    'Start script'
    [IO.File]::WriteAllText((Join-Path $target 'claude.cmd'), "@echo HIJACKED`r`n")
    $env:FAKE_EXIT = '0'
    $r = (cmd /d /c "`"$cmd`"") -join "`n"
    Test-That 'passes the name' ($LASTEXITCODE -eq 0 -and $r -match 'ARGS remote-control --name "Test PC"')
    Test-That 'ignores a claude.cmd inside the folder' ($r -notmatch 'HIJACKED')
    $env:FAKE_EXIT = '3'
    $r = ('' | cmd /d /c "`"$cmd`"") -join "`n"
    Test-That 'stays open on errors' ($LASTEXITCODE -eq 1 -and $r -match 'stopped with an error')

    'Second run'
    Add-Content (Join-Path $target 'CLAUDE.md') 'my own rule'
    Invoke-Setup @('y', 'y') @('--skip-sleep', '--skip-style', '--no-start')
    Test-That 'does not ask to sign in again' ($code -eq 0 -and $out -match 'Already signed in')
    Test-That 'keeps edited files' ((Get-Content (Join-Path $target 'CLAUDE.md') -Raw) -match 'my own rule')

    'Uninstall'
    Set-Content (Join-Path $target 'work\result.txt') 'keep me'
    Invoke-Setup @('y') @('--uninstall')
    Test-That 'succeeds' ($code -eq 0)
    Test-That 'removes shortcuts' (-not (Get-ChildItem $desk, $start))
    Test-That 'removes the start script and icon' (-not (Test-Path $cmd) -and -not (Test-Path (Join-Path $target 'remote.ico')))
    Test-That 'keeps edited CLAUDE.md and work files' ((Test-Path (Join-Path $target 'CLAUDE.md')) -and (Test-Path (Join-Path $target 'work\result.txt')))

    'Look'
    $window = 'HKCU:\Console\Claude Remote Control'
    $fonts = 'HKCU:\Software\Microsoft\Windows NT\CurrentVersion\Fonts'
    $fontName = 'Newsreader Terminal (TrueType)'
    function Get-Look {
        $w = if (Test-Path $window) { (Get-ItemProperty $window | Select-Object FaceName, FontSize, ColorTable03 | ConvertTo-Json -Compress) } else { 'none' }
        $n = if (Test-Path $fonts) { (Get-ItemProperty $fonts).$fontName }
        "$w | $n"
    }
    $before = Get-Look
    $clean = $before -eq 'none | '
    $target = Join-Path $root 'look'
    Invoke-Setup @('n', 'n', 'y') @('--skip-sleep', '--no-start')
    $during = Get-Look
    Test-That 'succeeds' ($code -eq 0)
    Test-That 'font and window settings are present' ($during -match 'Newsreader Terminal' -and $during -match 'NewsreaderTerminal-Regular.ttf')
    if ($clean) { Test-That 'uses Claude orange for color 3' ((Get-ItemProperty $window).ColorTable03 -eq (217 + 119 * 256 + 87 * 65536)) }
    else { Test-That 'keeps settings that were already there' ($during -eq $before) }
    Invoke-Setup @('y') @('--uninstall')
    Test-That 'uninstall puts everything back' ($code -eq 0 -and (Get-Look) -eq $before)

    'Bad input'
    foreach ($bad in @('--name', 'a"&calc'), @('--folder', 'relative'), @('--folder', 'C:\'), @('--nope')) {
        $null = & $exe $bad
        Test-That "rejects $bad" ($LASTEXITCODE -eq 1)
    }
} finally {
    $env:PATH = $oldPath
    $env:USERPROFILE = $oldProfile
    Remove-Item $root -Recurse -Force
}
if ($failed) { "$failed check(s) failed"; exit 1 }
'All checks passed'
exit 0 # otherwise the exit code of the last rejected input would be reported
