"""「换一款」上那个大名字（黑纸、龙鳞、雨夜……）用的宋体：从思源宋体里抠出用得着的那几十个字，放进 App 的图片资源里。
用法：python3 app/gen_title_font.py [NotoSerifSC-VF.ttf 在哪]

为什么要它：iPhone 上没有自带的中文宋体，系统的衬线字（New York）碰到中文会变回苹方；效果图（prototype/loadout）上是宋体。
字体是 Noto Serif SC（思源宋体），SIL Open Font License 1.1：可以抠一部分、可以嵌进 App 里卖，
版权和许可那几行要跟着字体走（写在字体文件自己的名称表里，这里留着没动），抠出来的不能再叫原来的名字（所以改了名）。

要哪些字从 Names.swift 里数：加了新的款式、新的地方，再跑一遍。漏了也不会坏，那个名字整个用回系统的字（LoadoutPanel 的 TitleFont）。
「全套」那个标题（FullSetView）、「真烟怎么记」那一页的标题和两张卡上的名字（LogStyleView）也用它。
要装 fontTools；Windows 11 自带这个字体，别的电脑要自己准备一份。
"""
import json
import pathlib
import re
import sys

from fontTools import subset
from fontTools.ttLib import TTFont
from fontTools.varLib import instancer

APP = pathlib.Path(__file__).resolve().parent
OUT = APP / "Cigrate" / "Assets.xcassets" / "Loadout" / "TitleFont.dataset"
SOURCE = pathlib.Path("C:/Windows/Fonts/NotoSerifSC-VF.ttf")
# 名字写在这几个类型的 title 里
TYPES = ["CigaretteKind", "LighterSkin", "LighterStuff", "Backdrop", "Seat", "LogStyle"]
# LoadoutPanel.swift 里另外有的几个，再加购买那一层的标题（FullSetView）、「真烟怎么记」那一页的标题（LogStyleView）
EXTRA = "高铁飞机自己做的全套真烟怎么记"
WEIGHT = 600
# 一行多高（几分之一个字高）：照效果图的 1.1 倍排，原来的字体上下留得太宽
ASCENT, DESCENT = 982, -118


def wanted():
    source = (APP / "Cigrate" / "Names.swift").read_text(encoding="utf-8")
    found = set(EXTRA)
    for name in TYPES:
        block = re.search(r"^extension " + name + r" \{\n(.*?)^\}", source, re.S | re.M)
        if not block:
            sys.exit(f"Names.swift 里找不到 {name}")
        for text in re.findall(r'tr\("([^"]*)"\)', block.group(1)):
            found |= {c for c in text if ord(c) > 0x2E80}
    return "".join(sorted(found))


def main():
    path = pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else SOURCE
    letters = wanted()
    font = instancer.instantiateVariableFont(TTFont(path), {"wght": WEIGHT})
    options = subset.Options()
    options.hinting = False
    options.layout_features = []
    options.name_IDs = ["*"]
    options.notdef_outline = True
    options.drop_tables += ["BASE", "GDEF", "GPOS", "GSUB", "STAT", "gasp", "vhea", "vmtx", "DSIG", "MVAR", "HVAR", "avar"]
    cutter = subset.Subsetter(options)
    cutter.populate(text=letters)
    cutter.subset(font)
    missing = [c for c in letters if ord(c) not in font.getBestCmap()]
    if missing:
        sys.exit("字体里没有：" + "".join(missing))
    # 换个名字；版权（0）、许可（13、14）、作者（9）留着
    names = font["name"]
    for index, text in {1: "NotACig Title", 2: "SemiBold", 3: "NotACig Title 1.0", 4: "NotACig Title SemiBold",
                        6: "NotACigTitle-SemiBold", 10: "A subset of Noto Serif SC (SemiBold), renamed. Only the characters used by one screen."}.items():
        names.setName(text, index, 3, 1, 0x409)
    names.names = [n for n in names.names if n.nameID in (0, 1, 2, 3, 4, 5, 6, 9, 10, 13, 14)]
    font["hhea"].ascent, font["hhea"].descent, font["hhea"].lineGap = ASCENT, DESCENT, 0
    metrics = font["OS/2"]
    metrics.sTypoAscender, metrics.sTypoDescender, metrics.sTypoLineGap = ASCENT, DESCENT, 0
    metrics.usWinAscent, metrics.usWinDescent = ASCENT, -DESCENT
    metrics.usWeightClass = WEIGHT
    OUT.mkdir(parents=True, exist_ok=True)
    font["head"].modified = font["head"].created    # 每次跑出来的一样
    font.recalcTimestamp = False
    font.save(OUT / "title.ttf")
    (OUT / "Contents.json").write_text(json.dumps({
        "data": [{"filename": "title.ttf", "idiom": "universal", "universal-type-identifier": "public.truetype-ttf-font"}],
        "info": {"author": "xcode", "version": 1},
    }, indent=2) + "\n", encoding="utf-8", newline="\n")
    print(len(letters), "个字，", (OUT / "title.ttf").stat().st_size // 1024, "KB：", letters)


if __name__ == "__main__":
    main()
