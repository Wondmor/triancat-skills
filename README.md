# TrianCat Skills

给助手用的技能。技能正文只改这个仓库。

## 技能

| 技能 | 做什么 |
| --- | --- |
| `fab-library` | 从 Windows 本机 Epic 缓存列出 Fab 资源包并导出 Excel CSV。 |
| `steam-content-build` | 按项目里的 `steam-publish.json` 导出 Godot 预设，再用 Steam ContentBuilder 上传。上传后不切换玩家可见的版本。 |
| `steam-store-assets` | 按 Steam 当前尺寸检查、制作和修改商店图、库图、社区图。不把图传到 Steamworks。 |

每个游戏自己准备配置，不写进技能：

- 安装包：项目根目录的 `steam-publish.json`，以及对应的 `app_build_*.vdf`
- 商店图：项目根目录的 `steam-assets.json` 和它指向的图片目录
- 本机路径：技能目录里的 `local.json`（Godot 和 ContentBuilder 在这台电脑上的位置）。参考 `skills/steam-content-build/local.example.json`。不要提交 `local.json`。

## 安装

```bash
npx skills add Wondmor/triancat-skills -g
```

只装一个时加上 `--skill steam-content-build` 或 `--skill steam-store-assets`。

技能有更新时：

```bash
npx skills update -g
```

## 自己改技能

只改 `skills/` 里的文件，然后提交这个仓库。

本机如果把助手的技能目录联接到 `skills/技能名`，改完立刻就是正在用的那一份，不用再同步第二份。不要把技能文件夹再复制进游戏仓库。

商店图的尺寸检查可以挂到游戏项目的 `.cursor/hooks.json`，命令指到已安装技能的 `scripts/hook.ps1`。

## 再加一个技能

在 `skills/` 下新建一个文件夹，里面放 `SKILL.md`。文件夹名和文件开头的 `name` 相同，只用小写字母、数字和连字符。然后在上面的表里加一行。
