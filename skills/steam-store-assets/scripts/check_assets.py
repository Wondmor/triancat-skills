# -*- coding: utf-8 -*-
"""按固定目录和文件名检查 Steam 上传图。不靠文件名猜测。"""
import json
import sys
from pathlib import Path

from PIL import Image

if hasattr(sys.stdout, "reconfigure"):
    sys.stdout.reconfigure(encoding="utf-8")

IMAGE_EXT = {".png", ".jpg", ".jpeg", ".webp", ".ico"}
SOURCE_EXT = {".psd", ".xcf", ".fig", ".ai", ".tif", ".tiff"}

# 路径相对 steam-assets 根目录。required 只对“必须有这张图”的槽位为真。
# 库头图可以缺，缺了就用商店形象图片。
SLOTS = {
    "store/header.png": ("形象图片", 920, 430, True, "png"),
    "store/small.png": ("小宣传图", 462, 174, True, "png"),
    "store/main.png": ("主宣传图", 1232, 706, True, "png"),
    "store/vertical.png": ("竖向宣传图", 748, 896, True, "png"),
    "store/background.png": ("页面背景", 1438, 810, False, "png"),
    "library/capsule.png": ("库胶囊", 600, 900, True, "png"),
    "library/header.png": ("库头图", 920, 430, False, "png"),
    "library/hero.png": ("库横幅", 3840, 1240, True, "png"),
    "library/logo.png": ("库徽标", None, None, True, "logo"),
    "community/shortcut.png": ("快捷方式图标", None, None, False, "shortcut"),
    "community/shortcut.ico": ("快捷方式图标", None, None, False, "shortcut"),
    "community/app-icon.jpg": ("客户端图标", 184, 184, True, "jpeg"),
    "bundle/header.png": ("捆绑包头图", 707, 232, False, "png"),
    "events/cover.png": ("活动封面", 800, 450, False, "png"),
    "events/header.png": ("活动头图", 1920, 622, False, "png"),
    "broadcast/left.png": ("直播左侧图", None, None, False, "broadcast"),
    "broadcast/right.png": ("直播右侧图", None, None, False, "broadcast"),
}

# 公开文章仍写 155×337。当前 Steam 模板画布是 199×433（2025-10-21）。两档都接受。
BROADCAST_SIZES = {(155, 337), (199, 433)}


def screenshot_ok(width, height):
    if width < 1920 or height < 1080 or height == 0:
        return False
    return abs((width / height) - (16 / 9)) < 0.02


def find_project(start):
    current = Path(start).resolve()
    if current.is_file():
        current = current.parent
    for folder in [current, *current.parents]:
        if (folder / "steam-assets.json").is_file():
            return folder
    return Path(start).resolve()


def asset_root(project):
    config_path = project / "steam-assets.json"
    relative = "steam-assets"
    if config_path.is_file():
        data = json.loads(config_path.read_text(encoding="utf-8"))
        relative = data.get("root", relative)
    root = Path(relative)
    if not root.is_absolute():
        root = project / root
    return root


def slot_for(relative):
    """header_schinese.png 归到 header.png 的规格。截图目录单独处理。"""
    relative = relative.replace("\\", "/")
    if relative.startswith("store/screenshots/"):
        return "screenshot"
    if relative in SLOTS:
        return relative
    folder, _, name = relative.rpartition("/")
    stem, dot, ext = name.rpartition(".")
    base, sep, _lang = stem.rpartition("_")
    if sep and base:
        candidate = f"{folder}/{base}.{ext}" if folder else f"{base}.{ext}"
        if candidate in SLOTS:
            return candidate
    return None


def open_image(path):
    with Image.open(path) as im:
        return im.size, im.mode, im.format


def check_slot(path, slot_key, size, mode):
    width, height = size
    title, want_w, want_h, _required, kind = SLOTS[slot_key]
    if kind == "logo":
        ok = (width == 1280 or height == 720) and "A" in mode and path.suffix.lower() == ".png"
        detail = "宽须为 1280 或高须为 720，PNG，要有透明通道"
    elif kind == "shortcut":
        ok = (width, height) in {(256, 256), (512, 512)} and path.suffix.lower() in {".png", ".ico"}
        detail = "须为 256 或 512 的正方形 PNG 或 ICO"
    elif kind == "jpeg":
        ok = (width, height) == (want_w, want_h) and path.suffix.lower() in {".jpg", ".jpeg"}
        detail = f"须为 {want_w}×{want_h} 的 JPEG"
    elif kind == "broadcast":
        ok = (width, height) in BROADCAST_SIZES
        detail = "须为 199×433（当前模板画布）或 155×337"
    else:
        ok = (width, height) == (want_w, want_h) and path.suffix.lower() == ".png"
        detail = f"须为 {want_w}×{want_h} 的 PNG"
    note = f"{title} 合格" if ok else f"{title} 不合格：{width}×{height} {mode}，{detail}"
    return ok, note


def check_tree(root):
    """返回 (是否通过, 文本行)。未知图片和错误尺寸都算不通过。"""
    lines = [f"检查 {root}"]
    if not root.is_dir():
        lines.append("找不到素材目录")
        return False, lines

    found = {key: [] for key in SLOTS}
    shots = []
    ok = True

    for path in sorted(root.rglob("*")):
        if not path.is_file():
            continue
        relative = path.relative_to(root).as_posix()
        suffix = path.suffix.lower()
        if suffix in SOURCE_EXT:
            ok = False
            lines.append(f"- {relative}: 源文件不要放进上传目录")
            continue
        if suffix not in IMAGE_EXT:
            continue
        try:
            size, mode, _fmt = open_image(path)
        except Exception as exc:
            ok = False
            lines.append(f"- {relative}: 打不开 ({exc})")
            continue
        slot = slot_for(relative)
        if slot == "screenshot":
            good = screenshot_ok(*size)
            shots.append(path if good else None)
            if not good:
                ok = False
            state = "合格" if good else "不合格，须为 16:9 且不低于 1920×1080"
            lines.append(f"- {relative}: {size[0]}×{size[1]} 商店截图 {state}")
            continue
        if slot is None:
            ok = False
            lines.append(f"- {relative}: {size[0]}×{size[1]} 不在上传清单里")
            continue
        passed, note = check_slot(path, slot, size, mode)
        lines.append(f"- {relative}: {note}")
        if passed:
            found[slot].append(path)
        else:
            ok = False

    lines.append("")
    lines.append("必需项:")
    for key, (title, _w, _h, required, kind) in SLOTS.items():
        if not required:
            continue
        if found[key]:
            lines.append(f"  有文件: {title}")
        elif key == "library/header.png" and found["store/header.png"]:
            lines.append("  有文件: 库头图（使用商店形象图片）")
        else:
            ok = False
            lines.append(f"  缺少: {title} -> {key}")
    shortcut_ok = found["community/shortcut.png"] or found["community/shortcut.ico"]
    if shortcut_ok:
        lines.append("  有文件: 快捷方式图标")
    else:
        ok = False
        lines.append("  缺少: 快捷方式图标 -> community/shortcut.png 或 community/shortcut.ico")
    good_shots = [item for item in shots if item is not None]
    if len(good_shots) >= 5:
        lines.append(f"  有文件: 商店截图 ({len(good_shots)} 张)")
    else:
        ok = False
        lines.append(f"  缺少: 商店截图合格 {len(good_shots)} 张，至少 5 张，放在 store/screenshots/")
    ignored, ignore_lines = check_editor_ignore(root)
    if ignore_lines:
        lines.append("")
        lines.extend(ignore_lines)
    return ok and ignored, lines


def check_editor_ignore(root):
    """上传目录如果在 Godot 项目里，必须被 .gdignore 排除，场景也不能直接引用。"""
    project = find_project(root)
    try:
        relative_root = root.resolve().relative_to(project.resolve()).as_posix()
    except ValueError:
        return True, []
    lines = []
    ok = True
    if not (root / ".gdignore").is_file():
        ok = False
        lines.append("- 缺少 .gdignore，Godot 会把上传图导入成游戏资源")
    imports = [p for p in root.rglob("*.import") if p.is_file()]
    if imports:
        ok = False
        lines.append(f"- 还有 {len(imports)} 个 .import。删掉后 Godot 才不再使用这些导入结果")
    needle = f"res://{relative_root}"
    scan_roots = [project / name for name in ("maps", "scripts", "Assets", "prefabs", "addons")]
    for folder in scan_roots:
        if not folder.is_dir():
            continue
        for path in folder.rglob("*"):
            if path.suffix.lower() not in {".tscn", ".cs", ".gd", ".tres", ".res"}:
                continue
            try:
                text = path.read_text(encoding="utf-8")
            except (OSError, UnicodeDecodeError):
                continue
            if needle in text.replace("\\", "/"):
                ok = False
                lines.append(f"- 游戏文件直接引用了上传目录: {path.relative_to(project)}")
    if ok:
        lines.append("- Godot 不会导入这个目录")
    return ok, lines


def main(argv):
    project = find_project(Path.cwd())
    args = argv[1:]
    if args and args[0] == "--project":
        project = Path(args[1])
        args = args[2:]
    root = asset_root(project)
    if args[:1] == ["--file"]:
        target = Path(args[1])
        if not target.is_file():
            print(f"找不到文件: {target}")
            return 2
        try:
            relative = target.resolve().relative_to(root.resolve()).as_posix()
        except ValueError:
            print(f"不在上传目录里: {target}")
            return 1
        # 单文件也走整树规则里的同一套判断，方便钩子只报这一张。
        passed, lines = check_tree(root)
        picked = [line for line in lines if line.startswith(f"- {relative}:")]
        print("\n".join(picked or lines))
        if not picked:
            return 1
        return 0 if "不合格" not in picked[0] and "不在上传清单" not in picked[0] and "源文件" not in picked[0] else 1
    passed, lines = check_tree(root)
    print("\n".join(lines))
    return 0 if passed else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv))
