"""两条分支都改了 Localizable.xcstrings、git 合不上的时候用：按一条一条的键来合。

git 是按行合的，这份文件的键又是排好序挨在一起的，两边各加几条字就老撞；按键来合就没事。
用法：合并（或者变基）停在这个文件的冲突上以后，在仓库根上跑

    python app/merge_strings.py

它从 git 里取出三份（分叉以前的、这边的、那边的），合好写回去；再跑 python app/check_strings.py 看一眼，
然后 git add app/Cigrate/Localizable.xcstrings。
两边动了同一条键、动得还不一样的，会列出来，留的是这边的那一份，要自己再看。
"""

import json
import subprocess
import sys

PATH = "app/Cigrate/Localizable.xcstrings"


def git(*arguments):
    return subprocess.run(["git", *arguments], capture_output=True, check=True).stdout.decode("utf-8")


def stage(number):
    """冲突的时候 git 手里的三份：1 是分叉以前的，2 是这边的，3 是那边的。"""
    try:
        return json.loads(git("show", f":{number}:{PATH}"))
    except subprocess.CalledProcessError:
        sys.exit(f"{PATH} 现在没有停在冲突上，用不着这个脚本")


def main():
    root = git("rev-parse", "--show-toplevel").strip()
    base, ours, theirs = stage(1), stage(2), stage(3)
    before, here, there = base["strings"], ours["strings"], theirs["strings"]
    merged, clashes = {}, []
    for key in set(before) | set(here) | set(there):
        old, mine, yours = before.get(key), here.get(key), there.get(key)
        if mine == yours or yours == old:
            value = mine  # 两边一样，或者只有这边动了
        elif mine == old:
            value = yours  # 只有那边动了
        else:
            clashes.append(key)
            value = mine if mine is not None else yours
        if value is not None:
            merged[key] = value
    ours["strings"] = {key: merged[key] for key in sorted(merged)}
    text = json.dumps(ours, ensure_ascii=False, indent=2, separators=(",", " : ")) + "\n"
    # 不指定换行：Windows 上写成 CRLF，别处是 LF，跟 git 取出来的文件一样
    with open(f"{root}/{PATH}", "w", encoding="utf-8") as file:
        file.write(text)
    print(f"合好了：{len(merged)} 条（分叉以前 {len(before)}，这边 {len(here)}，那边 {len(there)}）")
    for key in sorted(clashes):
        print(f"两边都动了，留的是这边的：「{key}」")


if __name__ == "__main__":
    main()
