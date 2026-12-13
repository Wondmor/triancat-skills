# 读取项目里的 steam-publish.json，按目标分别导出 Godot 预设，再复制到对应的 Steam Depot 目录并上传。
# 不设置 SetLive。机器路径放在技能目录的 local.json，不要写进这个脚本。
param(
    [Parameter(Mandatory = $true)]
    [string]$Target,

    [string]$ProjectRoot = "",

    [string]$Description = "",

    [switch]$SkipExport,

    [switch]$Preflight
)

$ErrorActionPreference = "Stop"
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
    $PSNativeCommandUseErrorActionPreference = $false
}

function Read-Utf8([string]$Path) {
    return [System.IO.File]::ReadAllText($Path)
}

function Write-Utf8([string]$Path, [string]$Text) {
    $utf8 = New-Object System.Text.UTF8Encoding $false
    [System.IO.File]::WriteAllText($Path, $Text, $utf8)
}

function Get-ActiveVdfText([string]$Raw) {
    $kept = foreach ($line in ($Raw -split "`r?`n")) {
        if ($line.TrimStart().StartsWith("//")) { continue }
        $line
    }
    return ($kept -join "`n")
}

function Read-JsonFile([string]$Path) {
    return (Read-Utf8 $Path) | ConvertFrom-Json
}

function Get-MachineConfig([string]$SkillRoot, [string]$ProjectRoot) {
    $godot = $env:GODOT_CONSOLE
    $builder = $env:STEAM_CONTENT_BUILDER
    $files = @(
        (Join-Path $SkillRoot "local.json"),
        (Join-Path $env:USERPROFILE ".agents\skills\steam-content-build\local.json"),
        (Join-Path $env:USERPROFILE ".cursor\skills\steam-content-build\local.json"),
        (Join-Path $ProjectRoot "steam-publish.local.json")
    )
    foreach ($file in $files) {
        if (-not (Test-Path -LiteralPath $file)) { continue }
        $json = Read-JsonFile $file
        if ($json.godot) { $godot = $json.godot }
        if ($json.contentBuilder) { $builder = $json.contentBuilder }
    }
    if ([string]::IsNullOrWhiteSpace($godot) -or [string]::IsNullOrWhiteSpace($builder)) {
        throw "没有找到本机的 Godot 或 ContentBuilder 路径。请在技能目录创建 local.json，或设置环境变量 GODOT_CONSOLE 和 STEAM_CONTENT_BUILDER。参考 local.example.json。不要把 local.json 发给别人。"
    }
    return [pscustomobject]@{ Godot = $godot; ContentBuilder = $builder }
}

function Get-PublishConfig([string]$ProjectRoot) {
    $path = Join-Path $ProjectRoot "steam-publish.json"
    if (-not (Test-Path -LiteralPath $path)) {
        throw "项目里没有 steam-publish.json。每个游戏自己写上传目标，技能里不保存 AppID。"
    }
    $json = Read-JsonFile $path
    if (-not $json.targets) { throw "steam-publish.json 里没有 targets。" }
    return $json
}

function Get-TargetEntry($PublishConfig, [string]$Name) {
    $prop = $PublishConfig.targets.PSObject.Properties | Where-Object { $_.Name -eq $Name } | Select-Object -First 1
    if (-not $prop) { throw "steam-publish.json 里没有目标 $Name" }
    return $prop.Value
}

function Get-BuildAccount([string]$ConfigPath) {
    $raw = Read-Utf8 $ConfigPath
    $match = [regex]::Match($raw, '(?s)"Accounts"\s*\{\s*"([^"]+)"')
    if (-not $match.Success) {
        throw "ContentBuilder 里还没有保存登录令牌。先在本机运行一次 steamcmd +login，输入密码和 Steam Guard，再执行 quit。不要把密码发到对话里。"
    }
    return $match.Groups[1].Value
}

function Get-PresetBlock([string]$ProjectRoot, [string]$PresetName) {
    $cfgPath = Join-Path $ProjectRoot "export_presets.cfg"
    if (-not (Test-Path -LiteralPath $cfgPath)) { throw "找不到 export_presets.cfg：$cfgPath" }
    $cfg = Read-Utf8 $cfgPath
    $blocks = [regex]::Split($cfg, '(?=\[preset\.\d+\])')
    foreach ($block in $blocks) {
        if ($block -match ('name="' + [regex]::Escape($PresetName) + '"')) { return $block }
    }
    throw "export_presets.cfg 里找不到预设 $PresetName"
}

function Get-PresetExportExe([string]$ProjectRoot, [string]$PresetName) {
    $block = Get-PresetBlock $ProjectRoot $PresetName
    $pathMatch = [regex]::Match($block, 'export_path="([^"]+)"')
    if (-not $pathMatch.Success) { throw "预设 $PresetName 没有 export_path" }
    $relative = $pathMatch.Groups[1].Value.Replace("/", "\")
    if ([System.IO.Path]::IsPathRooted($relative)) {
        return [System.IO.Path]::GetFullPath($relative)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $ProjectRoot $relative))
}

function Get-PresetFeature([string]$ProjectRoot, [string]$PresetName) {
    $block = Get-PresetBlock $ProjectRoot $PresetName
    $featureMatch = [regex]::Match($block, 'custom_features="([^"]*)"')
    if (-not $featureMatch.Success) { return "" }
    return $featureMatch.Groups[1].Value
}

function Get-UploadPlan([string]$AppVdfPath) {
    $raw = Read-Utf8 $AppVdfPath
    $active = Get-ActiveVdfText $raw
    if ($active -match '"SetLive"') {
        throw "已拒绝上传：$AppVdfPath 里的 SetLive 还开着。保持它被注释，上线版本在 Steam 后台切换。"
    }
    if ($active -match '"Preview"\s+"1"') {
        throw "已拒绝上传：$AppVdfPath 的 Preview 是 1，Steam 不会收到文件。把 Preview 改成 0。"
    }

    $appIdMatch = [regex]::Match($active, '"AppID"\s+"(\d+)"')
    $contentRootMatch = [regex]::Match($active, '"ContentRoot"\s+"([^"]+)"')
    $buildOutputMatch = [regex]::Match($active, '"BuildOutput"\s+"([^"]+)"')
    $depotMatches = [regex]::Matches($active, '"\d+"\s+"([^"]+\.vdf)"')
    if (-not $appIdMatch.Success -or -not $contentRootMatch.Success -or $depotMatches.Count -ne 1) {
        throw "无法解析 $AppVdfPath 。每个上传目标只支持一个 Depot。"
    }

    $scriptDir = Split-Path -Parent $AppVdfPath
    $contentRootValue = $contentRootMatch.Groups[1].Value
    if ([System.IO.Path]::IsPathRooted($contentRootValue)) {
        $contentRoot = [System.IO.Path]::GetFullPath($contentRootValue)
    } else {
        $contentRoot = [System.IO.Path]::GetFullPath((Join-Path $scriptDir $contentRootValue))
    }

    $depotFile = Join-Path $scriptDir $depotMatches[0].Groups[1].Value
    if (-not (Test-Path -LiteralPath $depotFile)) { throw "找不到 Depot 脚本 $depotFile" }
    $depotActive = Get-ActiveVdfText (Read-Utf8 $depotFile)
    $localMatches = [regex]::Matches($depotActive, '"LocalPath"\s+"([^"]+)"')
    if ($localMatches.Count -ne 1) { throw "Depot 脚本必须只有一条 LocalPath：$depotFile" }

    $local = $localMatches[0].Groups[1].Value
    $local = $local -replace '^\.[\\/]', ''
    $local = $local -replace '[\\/]\*$', ''
    $local = $local.TrimEnd('\', '/')
    if ([string]::IsNullOrWhiteSpace($local) -or $local -eq '*') {
        throw "LocalPath 指向了整个 ContentRoot，已拒绝复制，避免清空错误目录。"
    }

    $contentDir = [System.IO.Path]::GetFullPath((Join-Path $contentRoot $local))
    $rootPrefix = $contentRoot.TrimEnd('\') + '\'
    if (-not $contentDir.StartsWith($rootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
        throw "内容目录不在 ContentRoot 里面：$contentDir"
    }

    $buildOutput = Join-Path $contentRoot "..\output"
    if ($buildOutputMatch.Success) {
        $buildOutput = [System.IO.Path]::GetFullPath($buildOutputMatch.Groups[1].Value)
    }

    return [pscustomobject]@{
        AppVdf      = $AppVdfPath
        AppId       = $appIdMatch.Groups[1].Value
        ContentDir  = $contentDir
        BuildOutput = $buildOutput
    }
}

function Update-BuildDescription([string]$AppVdfPath, [string]$Desc) {
    if ($Desc -match '"') { throw "构建说明不能包含双引号。" }
    $raw = Read-Utf8 $AppVdfPath
    $updated = [regex]::Replace($raw, '("Desc"\s+")[^"]*(")', {
            param($m)
            $m.Groups[1].Value + $Desc + $m.Groups[2].Value
        }, 1)
    if ($updated -eq $raw) { throw "没有写上构建说明。检查 $AppVdfPath 里的 Desc。" }
    Write-Utf8 $AppVdfPath $updated
    $active = Get-ActiveVdfText $updated
    if ($active -match '"SetLive"') { throw "写入说明后发现 SetLive 被打开，已停止。" }
}

function Sync-Content([string]$ExportDir, [string]$ContentDir) {
    if ((Resolve-Path -LiteralPath $ExportDir).Path.TrimEnd('\') -eq $ContentDir.TrimEnd('\')) { return }
    if (-not (Test-Path -LiteralPath $ContentDir)) {
        New-Item -ItemType Directory -Path $ContentDir | Out-Null
    }
    & robocopy.exe $ExportDir $ContentDir /MIR /XF steam_appid.txt /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -ge 8) {
        throw "复制到 $ContentDir 失败，robocopy 退出码 $LASTEXITCODE"
    }
}

function Invoke-NativeLog([string]$FilePath, [string]$ArgumentLine, [string]$WorkingDirectory, [string]$LogPath) {
    $logDir = Split-Path -Parent $LogPath
    if (-not (Test-Path -LiteralPath $logDir)) {
        New-Item -ItemType Directory -Path $logDir | Out-Null
    }
    $command = "cd /d `"$WorkingDirectory`" && `"$FilePath`" $ArgumentLine > `"$LogPath`" 2>&1"
    & cmd.exe /c $command | Out-Null
    return $LASTEXITCODE
}

function Invoke-GodotExport([string]$GodotConsole, [string]$ProjectRoot, [string]$PresetName, [string]$ExePath, [string]$LogPath) {
    $exportDir = Split-Path -Parent $ExePath
    if (-not (Test-Path -LiteralPath $exportDir)) {
        New-Item -ItemType Directory -Path $exportDir | Out-Null
    }
    Get-ChildItem -LiteralPath $exportDir -Force | Remove-Item -Recurse -Force
    Write-Host "正在导出 $PresetName -> $ExePath"
    $code = Invoke-NativeLog $GodotConsole "--headless --path `"$ProjectRoot`" --export-release `"$PresetName`" `"$ExePath`"" $ProjectRoot $LogPath
    if ($code -ne 0 -or -not (Test-Path -LiteralPath $ExePath)) {
        throw "Godot 导出失败，退出码 $code 。日志：$LogPath"
    }
}

function Invoke-SteamUpload([string]$SteamCmd, [string]$Account, [string]$AppVdfPath, [string]$LogPath) {
    $builder = Split-Path -Parent $SteamCmd
    $relativeVdf = "..\scripts\" + (Split-Path -Leaf $AppVdfPath)
    Write-Host "正在上传 $relativeVdf"
    $steamArgs = "+@ShutdownOnFailedCommand 1 +@NoPromptForPassword 1 +login $Account +run_app_build `"$relativeVdf`" +quit"
    return Invoke-NativeLog ".\steamcmd.exe" $steamArgs $builder $LogPath
}

if ([string]::IsNullOrWhiteSpace($ProjectRoot)) {
    $ProjectRoot = (Get-Location).Path
}
$ProjectRoot = (Resolve-Path -LiteralPath $ProjectRoot).Path
$skillRoot = Split-Path -Parent $PSScriptRoot

$machine = Get-MachineConfig $skillRoot $ProjectRoot
$publish = Get-PublishConfig $ProjectRoot
$godot = $machine.Godot
$contentBuilder = $machine.ContentBuilder
$steamCmd = Join-Path $contentBuilder "builder\steamcmd.exe"
$configVdf = Join-Path $contentBuilder "builder\config\config.vdf"
$scriptsDir = Join-Path $contentBuilder "scripts"

if (-not (Test-Path -LiteralPath $godot)) { throw "找不到 Godot：$godot" }
if (-not (Test-Path -LiteralPath $steamCmd)) { throw "找不到 steamcmd：$steamCmd" }
if (-not (Test-Path -LiteralPath $configVdf)) { throw "找不到 SteamCMD 配置：$configVdf" }

$available = @($publish.targets.PSObject.Properties.Name)
if ($Target -eq "All") {
    $names = $available
} elseif ($Target -eq "Both") {
    $names = @($available | Where-Object { $_ -eq "Demo" -or $_ -eq "Playtest" })
    if ($names.Count -lt 2) { throw "这个项目没有同时配置 Demo 和 Playtest。可选：$($available -join ', ')、All" }
} else {
    $match = @($available | Where-Object { $_.ToLowerInvariant() -eq $Target.ToLowerInvariant() })
    if ($match.Count -ne 1) { throw "没有这个上传目标：$Target。可选：$($available -join ', ')、All" }
    $names = @($match[0])
}

$account = Get-BuildAccount $configVdf
$plans = @()
foreach ($name in $names) {
    $entry = Get-TargetEntry $publish $name
    if ([string]::IsNullOrWhiteSpace($entry.preset) -or [string]::IsNullOrWhiteSpace($entry.appVdf)) {
        throw "目标 $name 必须同时写 preset 和 appVdf。"
    }
    $appVdf = Join-Path $scriptsDir $entry.appVdf
    if (-not (Test-Path -LiteralPath $appVdf)) { throw "找不到 $appVdf" }
    $upload = Get-UploadPlan $appVdf
    $exe = Get-PresetExportExe $ProjectRoot $entry.preset
    if (-not [string]::IsNullOrWhiteSpace($entry.feature)) {
        $actual = Get-PresetFeature $ProjectRoot $entry.preset
        if ($actual -ne $entry.feature) {
            throw "预设 $($entry.preset) 的构建模式是 $actual ，目标 $name 要求 $($entry.feature)。不同内容的包不能混用。"
        }
    }
    $plans += [pscustomobject]@{
        Name        = $name
        Preset      = [string]$entry.preset
        ExePath     = $exe
        AppId       = $upload.AppId
        AppVdf      = $upload.AppVdf
        ContentDir  = $upload.ContentDir
        BuildOutput = $upload.BuildOutput
    }
}

$exportDirs = @($plans | ForEach-Object { (Split-Path -Parent $_.ExePath).TrimEnd('\').ToLowerInvariant() })
$contentDirs = @($plans | ForEach-Object { $_.ContentDir.TrimEnd('\').ToLowerInvariant() })
if (($exportDirs | Select-Object -Unique).Count -ne $exportDirs.Count -or ($contentDirs | Select-Object -Unique).Count -ne $contentDirs.Count) {
    throw "多个上传目标的导出目录或 Steam 内容目录重叠了。每种构建模式必须各用各的目录。"
}

Write-Host "构建账号已从 config.vdf 读到，上传时不会填写密码。"
foreach ($plan in $plans) {
    Write-Host ("[{0}] App {1}  预设 {2}" -f $plan.Name, $plan.AppId, $plan.Preset)
    Write-Host ("  先导出到：{0}" -f $plan.ExePath)
    Write-Host ("  再复制到：{0}" -f $plan.ContentDir)
    Write-Host ("  后台：https://partner.steamgames.com/apps/builds/{0}" -f $plan.AppId)
}

if ($Preflight) {
    Write-Host "预检通过。没有导出，也没有上传。"
    exit 0
}

$results = @()
foreach ($plan in $plans) {
    if (-not (Test-Path -LiteralPath $plan.BuildOutput)) {
        New-Item -ItemType Directory -Path $plan.BuildOutput | Out-Null
    }
    $stamp = Get-Date -Format "yyyyMMdd-HHmmss"
    if (-not $SkipExport) {
        $exportLog = Join-Path $plan.BuildOutput ("godot-export-{0}-{1}.log" -f $plan.Name, $stamp)
        Invoke-GodotExport $godot $ProjectRoot $plan.Preset $plan.ExePath $exportLog
    } elseif (-not (Test-Path -LiteralPath $plan.ExePath)) {
        throw "没有已导出的文件：$($plan.ExePath)"
    }

    $exportDir = Split-Path -Parent $plan.ExePath
    Sync-Content $exportDir $plan.ContentDir
    $stagedExe = Join-Path $plan.ContentDir (Split-Path -Leaf $plan.ExePath)
    if (-not (Test-Path -LiteralPath $stagedExe)) {
        throw "复制后内容目录里没有 $(Split-Path -Leaf $plan.ExePath)"
    }

    $desc = $Description
    if ([string]::IsNullOrWhiteSpace($desc)) {
        $desc = "{0} {1}" -f $plan.Name, (Get-Date -Format "yyyy-MM-dd HH:mm")
    }
    Update-BuildDescription $plan.AppVdf $desc

    $uploadLog = Join-Path $plan.BuildOutput ("steamcmd-{0}-{1}.log" -f $plan.AppId, $stamp)
    $exitCode = Invoke-SteamUpload $steamCmd $account $plan.AppVdf $uploadLog
    $logText = ""
    if (Test-Path -LiteralPath $uploadLog) { $logText = Read-Utf8 $uploadLog }
    $buildMatch = [regex]::Match($logText, 'Successfully finished AppID (\d+) build \(BuildID (\d+)\)')
    if (-not $buildMatch.Success) {
        $hint = "上传失败，退出码 $exitCode 。日志：$uploadLog 。并查看 $($plan.BuildOutput) 里更新的 Steam 日志。"
        if ($logText -match "password|Steam Guard|Login Failure|Invalid Password") {
            $hint += " 登录令牌失效。在本机终端运行 `"$steamCmd +login $account`" ，自己输入密码和验证码，成功后输入 quit。不要把密码发到对话里。"
        }
        throw $hint
    }

    $results += [pscustomobject]@{
        Name    = $plan.Name
        AppId   = $buildMatch.Groups[1].Value
        BuildId = $buildMatch.Groups[2].Value
        Desc    = $desc
        ExeName = Split-Path -Leaf $plan.ExePath
    }
}

Write-Host ""
Write-Host "上传完成。这些 Build 还没有上线。"
foreach ($result in $results) {
    Write-Host ("{0}  App {1}  BuildID {2}  （{3}）" -f $result.Name, $result.AppId, $result.BuildId, $result.Desc)
    Write-Host ("  在后台切换上线版本：https://partner.steamgames.com/apps/builds/{0}" -f $result.AppId)
    Write-Host ("  确认启动项是 {0}" -f $result.ExeName)
}
exit 0
