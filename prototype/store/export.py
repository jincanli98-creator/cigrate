#!/usr/bin/env python3
"""出能交给 App Store 的那十张截图（中英文各五张，1179 × 2556，不带透明）。

    python prototype/store/export.py 原大截图的文件夹 [输出的文件夹]

怎么来：
1. 云端按原大截（状态栏 9:41）：app-shots.yml 带 -f full=true，名字照「语言-画面」起，
   画面是 index.html 的 SHOTS 里那五个：zh-calm、zh-top、zh-ledger、zh-trip、zh-widgets，英文的是 en- 打头。
   用的启动参数记在 AGENTS.md「商店截图」那一段。
2. 把附件里的 jpg 下到一个文件夹，跑这个脚本：它照 index.html 的版式，拿无界面的 Edge 一张一张按原大截下来。
输出默认在 reports/商店截图/（只在本机，不进仓库）。只在 Windows 上跑过（找的是 Edge）。
"""
import pathlib
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent.parent
SHOTS = ["calm", "top", "ledger", "trip", "widgets"]
SIZE = (1179, 2556)
EDGES = [pathlib.Path("C:/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"),
         pathlib.Path("C:/Program Files/Microsoft/Edge/Application/msedge.exe")]


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    taken = pathlib.Path(sys.argv[1]).resolve()
    out = pathlib.Path(sys.argv[2]).resolve() if len(sys.argv) > 2 else ROOT / "reports" / "商店截图"
    edge = next((e for e in EDGES if e.exists()), None)
    if edge is None:
        sys.exit("没找到 Edge")

    # 版式里的图是照「语言/画面.jpg」找的：把下下来的那一堆照这个摆进一个临时的文件夹
    work = pathlib.Path(tempfile.mkdtemp(prefix="store-"))
    try:
        for lang in ("zh", "en"):
            (work / lang).mkdir()
            for shot in SHOTS:
                source = taken / f"{lang}-{shot}.jpg"
                if not source.exists():
                    sys.exit(f"少一张：{source}")
                # 云端的模拟器截出来是 1206 × 2622 或者 1179 × 2556（看是哪一种手机），都够；缩过的（长边 1700）不行
                if Image.open(source).width < SIZE[0]:
                    sys.exit(f"{source.name} 不是原大的（{Image.open(source).size}），截的时候带上 -f full=true")
                shutil.copy(source, work / lang / f"{shot}.jpg")
        out.mkdir(parents=True, exist_ok=True)
        for lang in ("zh", "en"):
            for number, shot in enumerate(SHOTS, start=1):
                raw = work / f"{lang}-{number}.png"
                url = f"{(HERE / 'index.html').as_uri()}?lang={lang}&one={number}&src={work.as_uri()}&ext=jpg"
                subprocess.run([str(edge), "--headless=new", "--disable-gpu", "--hide-scrollbars",
                                f"--user-data-dir={work / 'profile'}", f"--window-size={SIZE[0]},{SIZE[1]}",
                                f"--screenshot={raw}", url], check=True, capture_output=True)
                picture = Image.open(raw).convert("RGB")  # 商店不收带透明的
                if picture.size != SIZE:
                    sys.exit(f"{raw.name} 截出来是 {picture.size}，不是 {SIZE}")
                target = out / f"{lang}-{number}-{shot}.png"
                picture.save(target, optimize=True)
                print(target.name, target.stat().st_size // 1024, "KB")
    finally:
        shutil.rmtree(work, ignore_errors=True)
    print("都在", out)


if __name__ == "__main__":
    main()
