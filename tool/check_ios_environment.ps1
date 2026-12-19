param(
    [string]$RepoRoot = (Split-Path -Parent $PSScriptRoot)
)

$ErrorActionPreference = "SilentlyContinue"
$isMac = ($IsMacOS -eq $true)
$isWindowsHost = ($IsWindows -eq $true)

Write-Output "platform=$([System.Runtime.InteropServices.RuntimeInformation]::OSDescription)"
Write-Output "windows=$isWindowsHost"
Write-Output "macos=$isMac"
Write-Output "xcodebuild=$([bool](Get-Command xcodebuild -ErrorAction SilentlyContinue))"
$flutterCommand = Get-Command flutter -ErrorAction SilentlyContinue
$flutterKnownPath = @("D:\flutter\bin\flutter.bat", "D:\flutter\bin\flutter") |
    Where-Object { Test-Path $_ } |
    Select-Object -First 1
Write-Output "flutter=$([bool]($flutterCommand -or $flutterKnownPath))"
Write-Output "git=$([bool](Get-Command git -ErrorAction SilentlyContinue))"

$idevice = Get-Command idevice_id -ErrorAction SilentlyContinue
if ($idevice) {
    $devices = & $idevice.Source -l 2>$null
    Write-Output "connected_ios_devices=$(@($devices | Where-Object { $_ }).Count)"
} else {
    $appleDevices = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.FriendlyName -match "Apple iPhone|Apple iPad|Apple Mobile Device" })
    Write-Output "connected_apple_usb_entries=$($appleDevices.Count)"
}

$remote = $null
if (Test-Path (Join-Path $RepoRoot ".git")) {
    $remote = (& git -C $RepoRoot remote get-url origin 2>$null)
}
Write-Output "github_remote_configured=$([bool]$remote)"
Write-Output "github_remote=$remote"

$secretNames = @(
    "ASC_ISSUER_ID",
    "ASC_KEY_ID",
    "ASC_PRIVATE_KEY",
    "IOS_TEAM_ID",
    "IOS_CERTIFICATE_BASE64",
    "IOS_CERTIFICATE_PASSWORD",
    "IOS_PROVISIONING_PROFILE_BASE64"
)
foreach ($name in $secretNames) {
    $present = [bool][Environment]::GetEnvironmentVariable($name)
    Write-Output "env_${name}=$present"
}

$workflow = Join-Path $RepoRoot ".github/workflows/ios-build.yml"
$codemagic = Join-Path $RepoRoot "codemagic.yaml"
Write-Output "unsigned_ipa_workflow=$([bool](Test-Path $workflow))"
Write-Output "optional_testflight_pipeline=$([bool](Test-Path $codemagic))"
