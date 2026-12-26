param([int]$Port = 8787)

$ErrorActionPreference = 'Stop'
foreach ($currentPort in @($Port, 8443)) {
    $ruleName = "Airport Ledger Web LAN $currentPort"
    $existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
    if (-not $existing) {
        try {
            New-NetFirewallRule `
                -DisplayName $ruleName `
                -Direction Inbound `
                -Action Allow `
                -Protocol TCP `
                -LocalPort $currentPort `
                -Profile Private | Out-Null
        } catch {
            throw "添加防火墙规则需要管理员权限。请右键 PowerShell，选择“以管理员身份运行”，再执行本脚本。"
        }
    }
}
Write-Host "已允许专用网络访问端口 $Port 和 8443。请确认 Windows 当前网络类型为“专用网络”。"
