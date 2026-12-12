"""把仓库密钥 ASC_KEY_P8 写成 Xcode 认的 .p8 文件。

密钥是从网页上粘贴进去的，容易走样：换行变成 Windows 的、换行没了、多了空格、漏了开头结尾那两行。
Xcode 读 .p8 很严格，走样一点就报 invalidPEMDocument，所以这里先整理成标准格式再写出去；
实在不像一把密钥就直接报错，说清楚哪里不对。只打印长度这类信息，不打印密钥内容。

用法：python write_api_key.py <输出的 AuthKey.p8>，环境变量 ASC_KEY_P8。
"""
import base64
import binascii
import os
import re
import sys
import textwrap

WHERE = "在仓库的 Settings → Secrets and variables → Actions 里重新填 ASC_KEY_P8"
WHAT = "要填的是 AuthKey_xxxx.p8 用记事本打开以后的全文"


def fail(message):
    print(f"::error::ASC_KEY_P8 {message}")
    sys.exit(1)


def main():
    raw = os.environ.get("ASC_KEY_P8", "")
    # 有人会把换行写成字面上的 \n
    text = raw.replace("\\r", "").replace("\\n", "\n").replace("\r", "\n")
    lines = [line for line in text.split("\n") if line.strip()]
    framed = "-----BEGIN" in text and "-----END" in text
    print(f"密钥里存的内容：{len(raw)} 个字符，{len(lines)} 行，"
          f"{'有' if framed else '没有'}开头结尾那两行，{'有' if chr(13) in raw else '没有'} Windows 换行")
    if not text.strip():
        fail(f"是空的。{WHERE}，{WHAT}")

    label = re.search(r"-----BEGIN ([A-Z ]+)-----", text)
    body = re.sub(r"-----[^-]*-----", "", text)
    body = re.sub(r"\s+", "", body)
    try:
        der = base64.b64decode(body, validate=True)
    except (binascii.Error, ValueError):
        fail(f"不是 .p8 文件的内容：去掉头尾以后有 {len(body)} 个字符，里面有不该出现的字符或者缺了一截。"
             f"{WHERE}，{WHAT}")
    if not 100 <= len(der) <= 400 or der[0] != 0x30:
        fail(f"不像一把密钥：解出来 {len(der)} 个字节，正常是 150 左右。"
             f"{WHERE}，{WHAT}（不是密钥 ID，也不是 Issuer ID）")

    name = label.group(1) if label else "PRIVATE KEY"
    pem = f"-----BEGIN {name}-----\n" + "\n".join(textwrap.wrap(body, 64)) + f"\n-----END {name}-----\n"
    with open(sys.argv[1], "w", encoding="ascii", newline="\n") as f:
        f.write(pem)
    print(f"已整理成标准格式写出（密钥本体 {len(der)} 个字节）")


if __name__ == "__main__":
    main()
