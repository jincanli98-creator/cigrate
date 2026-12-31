#!/usr/bin/env python3
"""把 docs/ 里的网页推到放网页的那个公开小仓库（GitHub Pages）。

    python tools/publish_site.py            只看网上的跟 docs/ 差在哪，不推
    python tools/publish_site.py --push     推上去（一两分钟以后网上就是新的）

网页（首页、帮助、隐私说明）改的是这个仓库的 docs/；放到网上的是同一个账号下的另一个仓库 notacig：
这个仓库以后要转回私有，私有仓库在免费账号上开不了 Pages。那边是照 docs/ 原样搬过去的，别在那边改。
仓库是谁的从 origin 的地址里认；提交用 GitHub 给的匿名邮箱，不把本机配置的邮箱带到那个公开仓库里。
"""
import argparse
import json
import os
import re
import shutil
import stat
import subprocess
import sys
import tempfile

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOCS = os.path.join(ROOT, "docs")
SITE = "notacig"


def run(*cmd, cwd=None):
    done = subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, encoding="utf-8")
    if done.returncode != 0:
        sys.exit("没成：" + " ".join(cmd) + "\n" + done.stdout + done.stderr)
    return done.stdout.strip()


def unlock(remove, path, _):
    os.chmod(path, stat.S_IWRITE)
    remove(path)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--push", action="store_true")
    parser.add_argument("-m", "--message")
    args = parser.parse_args()

    origin = run("git", "remote", "get-url", "origin", cwd=ROOT)
    owner = re.search(r"github\.com[:/]([^/]+)/", origin).group(1)
    me = json.loads(run("gh", "api", "user"))
    mail = "%s+%s@users.noreply.github.com" % (me["id"], me["login"])
    stamp = run("git", "rev-parse", "--short", "HEAD", cwd=ROOT)

    work = tempfile.mkdtemp(prefix="site-")
    try:
        there = os.path.join(work, SITE)
        run("git", "clone", "--quiet", "--depth", "1", "https://github.com/%s/%s.git" % (owner, SITE), there)
        for name in os.listdir(there):
            if name == ".git":
                continue
            path = os.path.join(there, name)
            shutil.rmtree(path, onerror=unlock) if os.path.isdir(path) else os.remove(path)
        shutil.copytree(DOCS, there, dirs_exist_ok=True)
        # 不让 GitHub 拿 Jekyll 再加工一遍：文件照原样给出去
        open(os.path.join(there, ".nojekyll"), "w").close()

        run("git", "add", "-A", cwd=there)
        changed = run("git", "status", "--short", cwd=there)
        if not changed:
            print("网上的跟 docs/ 一样，不用推。")
            return
        print(changed)
        if not args.push:
            print("只是看看；要推上去加 --push。")
            return
        message = args.message or "跟上 App 仓库的 docs/（%s）" % stamp
        run("git", "-c", "user.name=" + me["login"], "-c", "user.email=" + mail,
            "commit", "--quiet", "-m", message, cwd=there)
        run("git", "push", "--quiet", "origin", "HEAD", cwd=there)
        print("推上去了：https://%s.github.io/%s/" % (owner, SITE))
    finally:
        shutil.rmtree(work, onerror=unlock)


if __name__ == "__main__":
    main()
