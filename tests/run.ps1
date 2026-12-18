param([string]$GameDir = 'E:\SteamLibrary\steamapps\common\just volleyball', [switch]$Dedicated)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root '.test'
[IO.Directory]::CreateDirectory($work) | Out-Null
foreach ($file in 'volleyball.exe','volleyball.pck','steam_api64.dll') {
    Copy-Item -LiteralPath (Join-Path $GameDir $file) -Destination $work -Force
}
& "$root/install.ps1" -GameDir $work
$cfg = Join-Path $work 'override.cfg'
$probe = "$PSScriptRoot/smoke.gd".Replace('\','/')
[IO.File]::AppendAllText($cfg, "SoloTest=`"*$probe`"`n")
if ($Dedicated) { [IO.File]::AppendAllText($cfg, "[solo_practice]`ndedicated=true`n") }
$process = Start-Process "$work/volleyball.exe" -WorkingDirectory $work -WindowStyle Hidden -PassThru -ArgumentList '--headless --single-threaded-scene --render-thread safe --fixed-fps 60 --quit-after 5000 --log-file test.log'
if (!$process.WaitForExit(90000)) {
    $process.Kill()
    throw 'Game test timed out'
}
$log = Get-Content "$work/test.log" -Encoding UTF8
$log | Select-String 'case |flight |ERROR:|FAIL|SOLO PASS'
if ($process.ExitCode -ne 0 -or $log -notcontains 'SOLO PASS' -or $log -match 'ERROR:') {
    throw "Check $work/test.log"
}
& "$root/install.ps1" -GameDir $work -Uninstall
