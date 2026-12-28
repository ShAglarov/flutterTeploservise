# Only for the MSIX staging tree. Inno does not need the Windows App Runtime.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Destination)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
$destinationPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Destination)
$work = Join-Path ([System.IO.Path]::GetTempPath()) ('pulse-wns-' + [guid]::NewGuid().ToString('N'))

function Get-SdkPackage([string]$Name, [string]$Version, [string]$Checksum) {
    $zip = Join-Path $work "$Name.zip"
    Invoke-WebRequest "https://api.nuget.org/v3-flatcontainer/$Name/$Version/$Name.$Version.nupkg" -OutFile $zip
    if ((Get-FileHash -LiteralPath $zip -Algorithm SHA256).Hash -ne $Checksum) {
        throw "Unexpected SHA256 for $Name $Version"
    }
    Expand-Archive -LiteralPath $zip -DestinationPath (Join-Path $work $Name)
}

New-Item -ItemType Directory -Path $work | Out-Null
try {
    $vswhere = Join-Path "${env:ProgramFiles(x86)}" 'Microsoft Visual Studio\Installer\vswhere.exe'
    $vs = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
    if (!$vs) { throw 'MSVC x64 build tools not found' }
    $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
    $envLines = & $env:ComSpec /d /c ('call "{0}" >nul && set' -f $vcvars)
    if ($LASTEXITCODE) { throw 'Could not initialize the MSVC x64 environment' }
    foreach ($line in $envLines) {
        if ($line -match '^([^=]+)=(.*)$') {
            [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
        }
    }

    # Microsoft.WindowsAppSDK 1.8.260921001 (stable) pins this Foundation
    # package. Project just the four WinRT namespaces that Pulse consumes.
    Get-SdkPackage 'microsoft.windowsappsdk.foundation' '1.8.260803002' 'b9232041afd605b606c6f78f442d92ead0076453f1f2a3260d2b7f8089bcab0e'
    Get-SdkPackage 'microsoft.windows.cppwinrt' '2.0.250303.1' '955e3051b35db1c00177ed14ab6b7b995c3b32a53fdb6c184ea53b1dba66e439'
    $metadata = Join-Path $work 'metadata'
    $projection = Join-Path $work 'generated'
    New-Item -ItemType Directory -Path $metadata, $projection | Out-Null
    foreach ($name in 'AppLifecycle', 'PushNotifications', 'AppNotifications', 'ApplicationModel.WindowsAppRuntime') {
        Copy-Item -LiteralPath "$work\microsoft.windowsappsdk.foundation\metadata\Microsoft.Windows.$name.winmd" -Destination $metadata
    }
    & "$work\microsoft.windows.cppwinrt\bin\cppwinrt.exe" -in sdk -in $metadata -out $projection
    if ($LASTEXITCODE) { throw 'Failed to generate Windows App SDK projections' }

    Push-Location $work
    try {
        & cl.exe /nologo /std:c++20 /EHsc /permissive- /utf-8 /LD /MT /O2 /W4 /Zc:__cplusplus /DNOMINMAX /DUNICODE /D_UNICODE "/I$projection" "$PSScriptRoot\pulse_wns.cpp" /link /OUT:PulseWns.dll windowsapp.lib user32.lib
        if ($LASTEXITCODE) { throw 'PulseWns.dll compilation failed' }
        $exports = & dumpbin.exe /nologo /exports PulseWns.dll
        if ($LASTEXITCODE -or !($exports -match '\bPulseWnsRun\b')) {
            throw 'PulseWns.dll does not expose the runner entry point'
        }
        New-Item -ItemType Directory -Path "$destinationPath\wns" -Force | Out-Null
        Copy-Item -LiteralPath "$work\PulseWns.dll" -Destination "$destinationPath\wns\PulseWns.dll" -Force
    } finally {
        Pop-Location
    }
} finally {
    Remove-Item -LiteralPath $work -Recurse -Force
}
