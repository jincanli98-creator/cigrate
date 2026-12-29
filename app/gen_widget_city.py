"""小组件用的城市底图：把 app/City.xcassets 里的几张缩小，存进 app/CigrateWidget/City.xcassets。

小组件一共只给 30 MB 内存，大图装不下几张；画的时候还要再裁成那一格那么大（见 CityPicture.swift 的 WidgetSkyline）。
底图重画过（prototype/close/city.html）就再跑一遍：python3 app/gen_widget_city.py （要装 Pillow；云端不跑这个，图是提交好的）
"""
import os
import shutil

from PIL import Image

root = os.path.dirname(os.path.abspath(__file__))
source, target = os.path.join(root, "City.xcassets"), os.path.join(root, "CigrateWidget", "City.xcassets")
# 宽和高跟大的那几张是同一个比例
SIZE = (900, 564)

for folder, _, names in os.walk(source):
    there = os.path.join(target, os.path.relpath(folder, source))
    os.makedirs(there, exist_ok=True)
    for name in names:
        if name.endswith(".jpg"):
            picture = Image.open(os.path.join(folder, name)).convert("RGB")
            assert abs(picture.width / picture.height - SIZE[0] / SIZE[1]) < 0.001, name
            picture.resize(SIZE, Image.LANCZOS).save(os.path.join(there, name), quality=86, optimize=True)
        else:
            shutil.copyfile(os.path.join(folder, name), os.path.join(there, name))
print("写好了", os.path.relpath(target, os.path.dirname(root)))
