#requires -Version 7.0
[CmdletBinding()]
param(
    [ValidateSet('desktop','pico','editor','test','capture','build')]
    [string]$Action = 'desktop',
    [string]$Godot = $env:GODOT_EXE
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent
$Lab = Join-Path $Root 'lab'
$Output = Join-Path $Root 'out'
if (-not $Godot) {
    $command = Get-Command godot -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { $Godot = $command.Source }
}
if (-not $Godot -or !(Test-Path -LiteralPath $Godot -PathType Leaf)) {
    throw '请用 -Godot 或 GODOT_EXE 指定 Godot 4.7.2 编辑器的完整路径。'
}
$Godot = (Resolve-Path -LiteralPath $Godot).Path
$null = New-Item -ItemType Directory -Force -Path $Output
$Job = Join-Path $Output ((Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0,6))
$null = New-Item -ItemType Directory -Path $Job

# Check both exit code and log. A GDScript parse error can leave Godot running or return zero.
function Invoke-LabProcess {
    param(
        [string]$Name, [string[]]$Arguments, [string]$Expect = '',
        [string]$Program = $Godot, [string]$Folder = $Lab, [switch]$Interactive
    )
    $log = Join-Path $Job "$Name.log"
    $info = [Diagnostics.ProcessStartInfo]::new()
    $info.FileName = $Program
    $info.UseShellExecute = $false
    $info.WorkingDirectory = $Folder
    if (!$Interactive) {
        $info.CreateNoWindow = $true
        $info.Environment['APPDATA'] = Join-Path $Job 'test-home'
        $info.Environment['LOCALAPPDATA'] = Join-Path $Job 'test-local'
        foreach ($dir in @('APPDATA','LOCALAPPDATA')) {
            $null = [IO.Directory]::CreateDirectory($info.Environment[$dir])
        }
    }
    foreach ($arg in @('--log-file',$log) + $Arguments) { $info.ArgumentList.Add($arg) }
    $proc = [Diagnostics.Process]::Start($info)
    try {
        if ($Interactive) { $proc.WaitForExit() }
        elseif (!$proc.WaitForExit(180000)) {
            $proc.Kill($true)
            throw "检测超时，请查看 $log"
        }
        $body = Get-Content -LiteralPath $log -Raw -Encoding utf8
        if ($proc.ExitCode -ne 0 -or (!$Interactive -and ($body -match '(?m)^\s*(?:SCRIPT )?ERROR:' -or $body -notmatch $Expect))) {
            throw "未通过 $Name，退出码 $($proc.ExitCode)。请查看 $log"
        }
    } finally {
        $proc.Dispose()
    }
}

function Test-LabSource {
    param([string]$Folder)
    $common = @('--xr-mode','off','--path',$Folder)
    Invoke-LabProcess 'import' ($common + @('--headless','--import')) -Folder $Folder
    Invoke-LabProcess 'checks' ($common + @('--headless','--script',"$Root/tests/check.gd")) 'LAB_CHECKS [1-9]\d* FAILURES 0' -Folder $Folder
    Invoke-LabProcess 'smoke' ($common + @('--headless','--quit-after','120','--','--smoke')) 'LAB_SMOKE_OK' -Folder $Folder
}

if ($Action -in @('desktop','pico','editor')) {
    $arguments = @('--path',$Lab,'--xr-mode',$(if ($Action -eq 'pico') {'on'} else {'off'}))
    if ($Action -eq 'editor') { $arguments += '--editor' }
    else { Invoke-LabProcess 'import' @('--headless','--xr-mode','off','--path',$Lab,'--import') }
    if ($Action -eq 'pico') { $arguments += @('--','--vr') }
    Invoke-LabProcess $Action $arguments -Interactive
    return
}

if ($Action -eq 'test') { Test-LabSource $Lab }
if ($Action -eq 'capture') {
    $imgs = Join-Path $Job 'captures'
    Invoke-LabProcess 'import' @('--headless','--xr-mode','off','--path',$Lab,'--import')
    Invoke-LabProcess 'capture' @('--xr-mode','off','--path',$Lab,'--script',"$Root/tests/capture.gd",'--',$imgs) 'LAB_CAPTURES 9'
    if (@(Get-ChildItem -LiteralPath $imgs -Filter '*.png' -File).Count -ne 9) { throw '截图不完整' }
}

if ($Action -eq 'build') {
    # Work from a clean project copy so no imported cache, personal reports or editor data enter the archive.
    $copy = Join-Path $Job 'source'
    $release = Join-Path $Job 'windows'
    $unpacked = Join-Path $Job '独立解压验证'
    $null = New-Item -ItemType Directory -Path $copy,$release
    foreach ($item in Get-ChildItem -LiteralPath $Lab -Force) {
        if ($item.Name -notin @('.godot','.git','export_credentials.cfg')) {
            Copy-Item -LiteralPath $item.FullName -Destination $copy -Recurse
        }
    }
    Test-LabSource $copy
    # Keep the real editor home for this command so standard installations can find their export templates.
    $exe = Join-Path $release 'Lab.exe'
    $export = @('--headless','--xr-mode','off','--path',$copy,'--export-release','Windows Desktop',$exe)
    Invoke-LabProcess 'export' $export -Folder $copy -Interactive
    $logBody = Get-Content -LiteralPath "$Job/export.log" -Raw
    if ($logBody -match '(?m)^\s*(?:SCRIPT )?ERROR:') { throw "导出报错，详见 $Job/export.log" }
    foreach ($file in @($exe, "$release/Lab.pck")) {
        if ((Get-Item -LiteralPath $file).Length -le 0) { throw "导出文件为空 $file" }
    }
    Copy-Item -LiteralPath "$Root/docs/Godot-LICENSE.txt","$Root/tools/Desktop.cmd","$Root/tools/PICO.cmd","$Root/docs/Start.txt" -Destination $release
    $version = (Select-String -LiteralPath "$copy/project.godot" -Pattern '^config/version="([0-9.]+)"$').Matches[0].Groups[1].Value
    $zip = Join-Path $Job "PCVR-Lab-$version-Windows.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($release, $zip)
    [IO.Compression.ZipFile]::ExtractToDirectory($zip, $unpacked)
    foreach ($file in Get-ChildItem -LiteralPath $release -File) {
        $expected = (Get-FileHash -LiteralPath $file.FullName).Hash
        if ($expected -ne (Get-FileHash -LiteralPath (Join-Path $unpacked $file.Name)).Hash) {
            throw "解压后哈希不同 $($file.Name)"
        }
    }
    $app = Join-Path $unpacked 'Lab.exe'
    Invoke-LabProcess 'package' @('--headless','--xr-mode','off','--quit-after','120','--','--smoke') 'LAB_SMOKE_OK' -Program $app -Folder $unpacked
    "$((Get-FileHash -LiteralPath $zip).Hash)  $([IO.Path]::GetFileName($zip))" | Set-Content -LiteralPath "$Job/SHA256SUMS.txt"
}
Write-Output "PASS $Action   $Job"
