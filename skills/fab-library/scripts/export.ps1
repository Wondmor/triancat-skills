param([string]$OutputPath)
$ErrorActionPreference = 'Stop'
$root = $env:LOCALAPPDATA
if ($root -match '\\Packages\\openai\.codex_[^\\]+\\AC\\#!sandbox\.') {
    $root = Join-Path $env:USERPROFILE 'AppData\Local'
}
$file = Join-Path $root 'com.epicgames.eglv2\fab\detect-cache\library-walk.json'
if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw '本机没有这份 Fab 资源库缓存。' }
try {
    $data = Get-Content -LiteralPath $file -Raw -Encoding UTF8 | ConvertFrom-Json
} catch { throw 'Fab 缓存读取或解析失败。' }
if ($data.listings -isnot [array] -or !$data.walkedAt) { throw 'Fab 缓存结构异常。' }
$time = ([datetimeoffset]$data.walkedAt).ToOffset([timespan]::FromHours(8))
$i = 0
$rows = @(foreach ($item in ($data.listings | Sort-Object title)) {
    if ([string]::IsNullOrWhiteSpace($item.title)) { throw '资源包名称缺失。' }
    $i++
    [pscustomobject]@{'序号'=$i; '资源包名称'=$item.title}
})
$path = $null
if ($OutputPath) {
    $path = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
    $csv = if (!$i) { '"序号","资源包名称"' } elseif ($PSVersionTable.PSVersion.Major -lt 6) { $rows | ConvertTo-Csv -NoTypeInformation } else { $rows | ConvertTo-Csv }
    $stream = [IO.File]::Open($path, 'CreateNew', 'Write')
    try {
        $writer = [IO.StreamWriter]::new($stream, [Text.UTF8Encoding]::new($true))
        try { foreach ($line in $csv) { $writer.WriteLine($line) } } finally { $writer.Dispose() }
    } finally { $stream.Dispose() }
}
[pscustomobject]@{Count=$i; WalkedAt=([datetimeoffset]$data.walkedAt).UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ'); Beijing=$time.ToString('yyyy-MM-dd HH:mm:ss'); Path=$path; Rows=$rows}
