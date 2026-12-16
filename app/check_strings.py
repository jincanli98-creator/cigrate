"""检查界面文字是不是每种语言都有。用法：python3 app/check_strings.py [--list]

扫 App 和小组件扩展的 Swift 源码（Cigrate/、CigrateWidget/），找出含中文的字符串字面量：
（扩展用的也是 App 的那份 Localizable.xcstrings，它自己有一个 tr()。）
- 界面文字一律写成 tr("中文原文", 参数...)：按设置里选的语言查，不能用插值，%@ 写在键里。
  不经过 tr() 的中文会报错，因为它不会跟着语言变。
- 行尾写了「// 原样显示」的跳过（比如语言选项里的「简体中文」）。
找到的文字必须是 Localizable.xcstrings 里的键，而且 LANGUAGES 里每种语言都有值。--list 把找到的界面文字都列出来。
core/ 里只有数值和记录的逻辑，不放界面文字，这里不扫。
（写法跟「一滑长图」的 check_strings.py 一样，去掉了控制中心扩展那部分。）
"""
import json
import pathlib
import re
import sys

APP = pathlib.Path(__file__).resolve().parent
TARGET = "Cigrate"
# 小组件扩展：源码也扫，界面文字用的是 App 的那一份
WIDGET = "CigrateWidget"
# 跟 gen_project.py 的 LANGUAGES 保持一致
LANGUAGES = ["en", "zh-Hans"]
CJK = re.compile(r"[㐀-鿿　-〿＀-￯]")
# 这些行里的中文不是界面文字，不翻译
SKIP = re.compile(r"// 原样显示")
SPECIFIER = re.compile(r"%(?:\d+\$)?(?:@|lld|ld|d|lf|f|\.\d+f)")


def literals(source):
    """源码里的字符串字面量：(行号, 内容, 所在那一行, 开头位置, 有没有插值)。插值换成 %@，注释跳过。"""
    lines = source.split("\n")
    found = []
    n = len(source)

    def line_of(pos):
        return source.count("\n", 0, pos) + 1

    def read_string(pos):
        """pos 指向开头的引号。返回 (内容, 结束后的位置, 有没有插值)。"""
        out = []
        interpolated = False
        pos += 1
        while pos < n:
            c = source[pos]
            if c == "\\":
                nxt = source[pos + 1]
                if nxt == "(":
                    pos = skip_code(pos + 2)
                    out.append("%@")
                    interpolated = True
                    continue
                out.append({"n": "\n", "t": "\t", '"': '"', "\\": "\\"}.get(nxt, nxt))
                pos += 2
                continue
            if c == '"':
                return "".join(out), pos + 1, interpolated
            out.append(c)
            pos += 1
        raise ValueError("字符串没结束")

    def skip_code(pos):
        """跳过插值里的代码，里面的字符串也收进 found。返回右括号之后的位置。"""
        depth = 0
        while pos < n:
            c = source[pos]
            if c == '"':
                start = pos
                text, pos, inner = read_string(pos)
                found.append((start, text, inner))
                continue
            if c == "(":
                depth += 1
            elif c == ")":
                if depth == 0:
                    return pos + 1
                depth -= 1
            pos += 1
        raise ValueError("插值没结束")

    i = 0
    while i < n:
        if source.startswith("//", i):
            i = source.find("\n", i)
            if i < 0:
                break
            continue
        if source.startswith("/*", i):
            i = source.find("*/", i) + 2
            continue
        if source[i] == '"':
            if source.startswith('"""', i):
                raise ValueError(f"第 {line_of(i)} 行：不支持多行字符串")
            start = i
            text, i, interpolated = read_string(i)
            found.append((start, text, interpolated))
            continue
        i += 1
    result = []
    for start, text, interpolated in found:
        line = line_of(start)
        result.append((line, text, lines[line - 1], start, interpolated))
    return result


def load_catalog(path):
    data = json.loads(path.read_text(encoding="utf-8"))
    values = {}
    for key, entry in data["strings"].items():
        values[key] = {lang: entry.get("localizations", {}).get(lang, {}).get("stringUnit", {}).get("value")
                       for lang in LANGUAGES}
    return data, values


def main():
    show = "--list" in sys.argv
    errors = []
    used = set()

    path = APP / TARGET / "Localizable.xcstrings"
    data, catalog = load_catalog(path)
    if data.get("sourceLanguage") != "en":
        errors.append("Localizable.xcstrings：sourceLanguage 应该是 en")

    for file in sorted((APP / TARGET).glob("*.swift")) + sorted((APP / WIDGET).glob("*.swift")):
        source = file.read_text(encoding="utf-8")
        try:
            found = literals(source)
        except ValueError as error:
            errors.append(f"{file.relative_to(APP)}：{error}")
            continue
        for line, text, code, start, interpolated in found:
            if not CJK.search(text) or SKIP.search(code):
                continue
            where = f"{file.relative_to(APP)}:{line}"
            if show:
                print(f"{where}  {text}")
            if not re.search(r"\btr\(\s*$", source[:start]):
                errors.append(f"{where}：「{text}」没写成 tr(\"...\")，不会跟着语言变")
                continue
            if interpolated:
                errors.append(f"{where}：tr() 的键里不能用插值，写成 %@ 再把值作为参数：「{text}」")
                continue
            used.add(text)
            if text not in catalog:
                errors.append(f"{where}：Localizable.xcstrings 里没有「{text}」")

    for key, values in catalog.items():
        for lang in LANGUAGES:
            value = values[lang]
            if not value:
                errors.append(f"「{key}」没有 {lang}")
                continue
            if sorted(SPECIFIER.findall(value)) != sorted(SPECIFIER.findall(key)):
                errors.append(f"「{key}」的 {lang} 占位符对不上：{value}")
        if values["en"] and CJK.search(values["en"]):
            errors.append(f"「{key}」的英文里有中文：{values['en']}")
        if key not in used:
            print(f"提醒：「{key}」代码里没用到")

    plist_path = APP / TARGET / "InfoPlist.xcstrings"
    _, plist = load_catalog(plist_path)
    info = (APP / TARGET / "Info.plist").read_text(encoding="utf-8")
    for key, values in plist.items():
        if f"<key>{key}</key>" not in info:
            errors.append(f"InfoPlist.xcstrings：Info.plist 里没有 {key}")
        for lang in LANGUAGES:
            if not values[lang]:
                errors.append(f"InfoPlist.xcstrings：{key} 没有 {lang}")

    for error in errors:
        print("错误：" + error)
    print(f"{'有问题' if errors else '每种语言都齐全'}（{len(errors)} 处）")
    sys.exit(1 if errors else 0)


if __name__ == "__main__":
    main()
