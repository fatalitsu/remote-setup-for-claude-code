# Builds dist\RemoteSetup.exe with the C# compiler that ships with Windows. No SDK or download needed.
$ErrorActionPreference = 'Stop'
$csc = Join-Path $env:windir 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path $csc)) { throw 'The .NET Framework 4 compiler was not found.' }

# Relative paths keep the name of the build folder out of the exe. No debug file is made for the same reason.
Push-Location $PSScriptRoot
try {
    New-Item -ItemType Directory -Force dist | Out-Null
    & $csc /nologo /target:exe /optimize+ /debug- /warnaserror+ /out:dist\RemoteSetup.exe `
        /win32icon:assets\app.ico /win32manifest:src\app.manifest `
        /reference:System.Management.dll /reference:System.Drawing.dll /reference:Microsoft.CSharp.dll `
        /resource:templates\CLAUDE.md,CLAUDE.md /resource:templates\start-remote.cmd,start-remote.cmd `
        /resource:assets\app.ico,app.ico /resource:fonts\NewsreaderTerminal-Regular.ttf,NewsreaderTerminal-Regular.ttf src\Program.cs src\IconMaker.cs
    if ($LASTEXITCODE -ne 0) { throw 'Build failed.' }
    $hash = (Get-FileHash dist\RemoteSetup.exe -Algorithm SHA256).Hash.ToLower()
    [IO.File]::WriteAllText((Join-Path $PSScriptRoot 'dist\RemoteSetup.exe.sha256'), "$hash  RemoteSetup.exe`n")
    "Built dist\RemoteSetup.exe ($hash)"
} finally { Pop-Location }
