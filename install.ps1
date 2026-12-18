param(
    [string]$GameDir = 'E:\SteamLibrary\steamapps\common\just volleyball',
    [switch]$Uninstall
)
$ErrorActionPreference = 'Stop'
$GameDir = (Resolve-Path -LiteralPath $GameDir).Path
foreach ($file in 'volleyball.exe','volleyball.pck') {
    if (!(Test-Path -LiteralPath (Join-Path $GameDir $file) -PathType Leaf)) {
        throw "Missing $file in $GameDir"
    }
}
$config = Join-Path $GameDir 'override.cfg'
$folder = Join-Path $GameDir 'SoloPractice'
$marker = '; Just Volleyball SoloPractice v1'
$installed = Test-Path -LiteralPath $config
$running = Get-Process -Name volleyball -ErrorAction SilentlyContinue |
    Where-Object { $_.Path -eq (Join-Path $GameDir 'volleyball.exe') }
if ($running -and ($Uninstall -or !$installed)) {
    throw 'Close Just Volleyball before installing or uninstalling.'
}
if ($installed -and (Get-Content -LiteralPath $config -First 1) -ne $marker) {
    throw "Existing override.cfg belongs to another mod. Left unchanged."
}
$files = 'solo.gd','challenge.gd'
if ($Uninstall) {
    if (!$installed) { return }
    Remove-Item -LiteralPath $config
    foreach ($name in $files) {
        $path = Join-Path $folder $name
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path }
    }
    if ((Test-Path -LiteralPath $folder) -and !(Get-ChildItem -LiteralPath $folder -Force)) {
        Remove-Item -LiteralPath $folder
    }
    Write-Output 'Removed SoloPractice. Personal bests retained.'
    return
}
if (!$installed -and (Test-Path -LiteralPath $folder)) { throw "Folder already exists: $folder" }
foreach ($name in $files) {
    if (!(Test-Path -LiteralPath "$PSScriptRoot/mod/$name")) { throw "Missing $name" }
}
[IO.Directory]::CreateDirectory($folder) | Out-Null
foreach ($name in $files) {
    Copy-Item -LiteralPath "$PSScriptRoot/mod/$name" -Destination $folder -Force
}
$autoload = $folder.Replace('\','/') + '/solo.gd'
if (!$running) {
    [IO.File]::WriteAllText($config, "$marker`n[autoload]`nSoloPractice=`"*$autoload`"`n")
} else {
    Write-Output 'Restart the game to load the updated scripts.'
}
Write-Output "Installed SoloPractice in $GameDir"
