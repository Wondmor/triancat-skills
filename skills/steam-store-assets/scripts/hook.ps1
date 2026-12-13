# 交给 Python 做尺寸检查。Python 找不到或启动失败时放行，避免卡住所有操作。
$ErrorActionPreference = "Stop"
$raw = [Console]::In.ReadToEnd()

$python = Join-Path $env:LOCALAPPDATA "Python\bin\python.exe"
if (-not (Test-Path -LiteralPath $python)) {
    $py = Get-Command py -ErrorAction SilentlyContinue
    if ($py) { $python = $py.Source }
}
if (-not (Test-Path -LiteralPath $python)) {
    Write-Output "{}"
    exit 0
}

$script = Join-Path $PSScriptRoot "hook_check.py"
$utf8 = New-Object System.Text.UTF8Encoding -ArgumentList $false
$start = New-Object System.Diagnostics.ProcessStartInfo
$start.FileName = $python
$start.Arguments = $script
$start.WorkingDirectory = (Get-Location).Path
$start.UseShellExecute = $false
$start.RedirectStandardInput = $true
$start.RedirectStandardOutput = $true
$start.CreateNoWindow = $true
$proc = [System.Diagnostics.Process]::Start($start)
$bytes = $utf8.GetBytes($raw)
$proc.StandardInput.BaseStream.Write($bytes, 0, $bytes.Length)
$proc.StandardInput.Close()
$out = $proc.StandardOutput.ReadToEnd()
$proc.WaitForExit()
if ([string]::IsNullOrEmpty($out)) { $out = "{}" }
[Console]::Out.Write($out)
exit 0
