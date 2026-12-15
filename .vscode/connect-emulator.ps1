param([Parameter(Mandatory)][ValidatePattern('^emulator-\d+$')][string]$DeviceId)

$ErrorActionPreference = 'Stop'
$properties = "$PSScriptRoot\..\apps\audio-translator\android\local.properties"
$sdkRoots = @(
    if (Test-Path -LiteralPath $properties) {
        foreach ($line in Get-Content -LiteralPath $properties) {
            if ($line -match '^sdk\.dir=(.+)$') {
                $Matches[1].Replace('\\', '\').Replace('\:', ':')
            }
        }
    }
    $env:ANDROID_HOME
    $env:ANDROID_SDK_ROOT
    "$env:LOCALAPPDATA\Android\Sdk"
)
$adb = $sdkRoots | Where-Object { $_ } |
    ForEach-Object { Join-Path $_ 'platform-tools\adb.exe' } |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } |
    Select-Object -First 1
if (-not $adb) {
    $adb = (Get-Command adb.exe -CommandType Application -ErrorAction SilentlyContinue).Source
}
if (-not $adb) { throw 'Cannot find adb.exe. Set ANDROID_HOME to the Android SDK directory.' }

& $adb -s $DeviceId reverse tcp:8000 tcp:8000
if ($LASTEXITCODE -ne 0) {
    throw "Could not connect $DeviceId to the gateway. Wait for Android to boot and retry Start."
}
Write-Host "Gateway available on $DeviceId at http://127.0.0.1:8000"
