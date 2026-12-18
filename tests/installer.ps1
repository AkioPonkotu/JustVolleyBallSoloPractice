& "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe" /nologo /main:Check /out:dist\Check.exe /resource:mod\solo.gd,solo.gd /resource:mod\challenge.gd,challenge.gd installer\Installer.cs installer\InstallerArt.cs tests\InstallerTest.cs
if ($LASTEXITCODE) { throw 'Test build failed' }
& .\dist\Check.exe @args
if ($LASTEXITCODE) { throw 'Test failed' }
