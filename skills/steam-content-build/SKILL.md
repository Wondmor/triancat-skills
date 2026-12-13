---
name: steam-content-build
description: >-
  Exports a Godot preset and uploads it with Steam ContentBuilder without
  setting a branch live. Use when packaging or uploading a Godot game to
  Steam, or when the user mentions ContentBuilder, SteamCMD, SteamPipe,
  /steam-upload, 上传 Steam, 正式版, Demo, or Playtest. Project targets come
  from steam-publish.json. The skill itself contains no app IDs.
---

# Steam 构建上传

把当前 Godot 项目的一个导出预设打成 Windows 包，再上传到 Steam。上传后停止。用户自己在 Steamworks 后台切换上线版本。

这个技能不绑定任何一个游戏。正文只在 [TrianCat Skills](https://github.com/Wondmor/triancat-skills) 里改，不要再复制一份到别的仓库。

## 安装

```bash
npx skills add Wondmor/triancat-skills --skill steam-content-build -g
```

已经安装过、仓库里的技能有更新时，执行 `npx skills update steam-content-build -g`。

`local.json` 只属于这一台电脑，放在技能目录里，不要提交，也不要发给别人。没有这份文件时按 `local.example.json` 新建：

```json
{
  "contentBuilder": "C:\\Steamworks\\sdk\\tools\\ContentBuilder",
  "godot": "C:\\Godot\\Godot_console.exe"
}
```

`contentBuilder` 是 Steamworks SDK 里的 ContentBuilder 目录。`godot` 是带控制台的 Godot 程序。C# 项目必须用带 .NET / mono 的版本。也可以改用环境变量 `STEAM_CONTENT_BUILDER` 和 `GODOT_CONSOLE`。

## 每个项目一份配置

在项目根目录放 `steam-publish.json`。一个上传目标对应一个 Godot 预设和一个 `app_build_*.vdf`。预设的 `custom_features` 不同，打出来的内容就不同，必须各导一次，不能把同一份导出复制给另一个 App。

```json
{
  "targets": {
    "Full": { "preset": "Full", "feature": "full", "appVdf": "app_build_APPID.vdf" },
    "Demo": { "preset": "Demo", "feature": "demo", "appVdf": "app_build_APPID.vdf" }
  }
}
```

`feature` 要和该预设的 `custom_features` 一致。不需要检查时可以不写。

Godot 预设的 `export_path` 是导出目录。vdf 里的 `LocalPath` 是 Steam 打包目录。两者不同时，先导出，再整份复制过去。导出目录里的文件留下来，上传之外还能用。

vdf 里的 `SetLive` 必须保持注释。`Preview` 必须是 `0`。

## 执行

先读当前项目的 `steam-publish.json`，再运行本技能目录里的 `scripts/publish.ps1`。工作目录是项目根目录。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File scripts/publish.ps1 -Target Full
```

`-Target` 用配置里的目标名。`All` 表示配置里的每一个目标各导一次、各传一次。没说传哪一个时，先问，不要猜。

不要把密码或 Steam Guard 写进命令。登录只用 ContentBuilder 里已经保存的账号。令牌失效时，让用户在本机终端自己执行 `steamcmd.exe +login 账号名`，不要把密码发到对话里。

## 结果

成功时汇报每个目标的 BuildID，以及 `https://partner.steamgames.com/apps/builds/AppID`。说明这些 Build 还没有上线。

失败时先看脚本日志，再看 vdf 里 `BuildOutput` 目录中的最新日志。
