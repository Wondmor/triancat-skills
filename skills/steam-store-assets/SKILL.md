---
name: steam-store-assets
description: >-
  Checks, creates, and edits Steam store, library, community, and event
  images to current Steamworks sizes and content rules. Use when the user
  mentions the Steam store page, capsule, library hero, library logo,
  header capsule, store screenshots, 商店素材, 胶囊图, 物料, or asks to
  resize, export, or replace store artwork.
---

# Steam 商店图像

管理本地要上传的 Steam 图。这个技能不写 App ID，也不负责把图传到 Steamworks。游戏安装包的上传用 `steam-content-build`，那是另一件事。

尺寸和禁令以 Steamworks 文档为准，记录在 [reference.md](reference.md)。2024 年 8 月起旧尺寸不再接受。导出被拒时，先打开 reference.md 里的官方链接核对，不要沿用记忆里的旧尺寸。

## 每个项目一份目录

在项目根目录放 `steam-assets.json`：

```json
{ "root": "steam-assets" }
```

`root` 是上传成品目录，相对项目根目录。换一款游戏就新建这份配置和下面的空目录，不要改技能里的路径。

只把最终要上传的图放进这个目录，文件名固定：

```text
steam-assets/
  store/header.png          形象图片 920×430
  store/small.png           小宣传图 462×174
  store/main.png            主宣传图 1232×706
  store/vertical.png        竖向宣传图 748×896
  store/background.png      页面背景 1438×810，可选
  store/screenshots/        商店截图，至少 5 张
  library/capsule.png       库胶囊 600×900
  library/header.png        库头图，可选；没有就用 store/header.png
  library/hero.png          库横幅 3840×1240，不能有字
  library/logo.png          库徽标，透明 PNG
  community/shortcut.png    快捷方式，256 或 512；也可以是 shortcut.ico
  community/app-icon.jpg    客户端图标 184×184 JPEG
  bundle/header.png         捆绑包头图 707×232，有捆绑包才要
  events/cover.png          活动封面 800×450，发活动才要
  events/header.png         活动头图 1920×622，可选
  broadcast/left.png        直播左侧图，可选
  broadcast/right.png       直播右侧图，可选
```

其他语言在文件名后加 API 语言代码，例如 `store/header_schinese.png`。规格和英语原件相同。

PSD、XCF、FIG、旧尺寸模板、预告片、媒体包、Valve 的 Steam 标志，都不要放进这个目录。

这个目录要放一个空的 `.gdignore`。Godot 看到它就不会导入里面的图，也不会打进游戏包。游戏里要用某张图时，复制到 `Assets` 或其他游戏目录再引用。场景、脚本不要写 `res://steam-assets/...`。

## 先检查

改图或出图之前，在游戏项目根目录执行本技能目录里的 `scripts/check_assets.py`。工作目录必须是含有 `steam-assets.json` 的项目根目录。

```powershell
python scripts/check_assets.py
```

先看缺哪张、哪张尺寸不对。只改用户点名的资产，不要顺手重做整套。

## 出图和改图

1. 认准资产种类，按 reference.md 的像素导出，多 1 像素也不要。
2. 基础胶囊只保留画面、游戏名、正式副标题。不要写折扣、愿望单、发售日、奖项、评分、别的产品。
3. Library Hero 不能有任何字。关键内容放在模板中心的安全区里。
4. Library Logo 只要透明底上的字标（可带标志图标）。宽度必须是 1280，或高度必须是 720，或两者都满足。
5. 四种基础宣传图的徽标位置和占比不同，按 reference.md 的「徽标位置和大小」执行。小宣传图的徽标要尽量填满画面；形象图片和主宣传图把徽标放在左侧、把玩法画面留在右侧；竖向宣传图把徽标放在顶部。页面背景不放徽标。出图后量徽标外接框，不在范围内就改，不要交出去。
6. 截图只放实机画面。至少 5 张，16:9，宽和高都不低于 1920×1080。概念图、过场静帧、奖项和宣传文案不要放进截图。
7. 带字标的图改名时一起改。Hero 不要加字。菜单用的裁切件单独存，不要覆盖商店原件。
8. 交付 PNG 或 JPEG。快捷方式图标可以是 256 或 512 的 PNG，Steam 会生成 ico。客户端小图标必须是 184×184 的 JPEG。不要把 PSD、XCF、FIG 当作上传文件。
9. 改完再跑一遍检查脚本。尺寸不对就不要说已经可以上传。项目里的钩子也会在写入 `steam-assets` 之后做同一次检查。

限时活动文案只能做 Artwork Override，最长 14 天，并且要翻译成游戏已支持的语言。基础胶囊不要写这种字。

## 钩子

项目的 `.cursor/hooks.json` 会在两种时候调用 `scripts/hook.ps1`：

- 用写入或终端命令改过 `steam-assets` 里的图之后，立刻检查
- 一轮工作结束时再查整套目录

尺寸不对时，钩子会把检查结果交回来，要求先改文件。Python 或 Pillow 不在这台电脑上时，钩子放行，不挡住其他工作。

换一款游戏时，把 `hooks.json` 里的命令指到这份技能的 `scripts/hook.ps1`。

## 不要做的

- 不要用 2024 年 8 月以前的胶囊尺寸。
- 不要在基础胶囊或库胶囊上加 “Wishlist”“On Sale”“Available Now”。
- 不要声称已经传到 Steam，除非这次对话里真的打开过后台并看到上传结果。
