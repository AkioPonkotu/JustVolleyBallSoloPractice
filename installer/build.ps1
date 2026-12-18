$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
New-Item -ItemType Directory -Force dist | Out-Null
& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /target:winexe /platform:x64 /optimize+ /out:dist\JustVolleyballSoloPractice.exe /resource:mod\solo.gd,solo.gd /resource:mod\challenge.gd,challenge.gd installer\Installer.cs installer\InstallerArt.cs
if ($LASTEXITCODE) { throw 'Build failed' }
