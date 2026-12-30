"""查传到 TestFlight 的版本苹果处理到哪了。只读，不改任何东西。

传上去以后苹果还要处理一阵（新 App 的头一个版本尤其久），处理完才能在手机的 TestFlight 里装。
这个脚本把最近传的几个版本和各自的状态列出来，不用去 App Store Connect 的网页上刷。

用法：python testflight_status.py <AuthKey.p8> <bundle ID>，环境变量 ASC_KEY_ID、ASC_ISSUER_ID。
"""
import json
import os
import re
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com/v1"

# 苹果处理安装包的状态
PROCESSING = {
    "PROCESSING": "苹果还在处理",
    "FAILED": "处理失败",
    "INVALID": "不合格，原因看苹果发的邮件",
    "VALID": "处理好了",
}
# 内部测试（自己和团队里的人）能不能装
TESTING = {
    "PROCESSING": "还在处理",
    "PROCESSING_EXCEPTION": "处理出错",
    "MISSING_EXPORT_COMPLIANCE": "要先在网页上回答出口合规的问题",
    "READY_FOR_BETA_TESTING": "可以测试了",
    "IN_BETA_TESTING": "正在测试",
    "EXPIRED": "过期了",
    "IN_EXPORT_COMPLIANCE_REVIEW": "出口合规审核中",
}
# 每次上传本身的状态。刚传上去的要过一阵才出现在版本列表里，这个更早：看得出是还在处理，还是被退回来了
UPLOADS = {
    "AWAITING_UPLOAD": "还没传完",
    "PROCESSING": "苹果收到了，还在处理",
    "FAILED": "被退回来了",
    "COMPLETE": "收下了",
}


def make_token(key_path, key_id, issuer):
    now = int(time.time())
    with open(key_path, encoding="utf-8") as f:
        key = f.read()
    return jwt.encode({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})


def get(path, query, token, needed=True):
    url = f"{API}/{path}?{urllib.parse.urlencode(query)}"
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.loads(response.read())
    except urllib.error.HTTPError as error:
        body = error.read().decode("utf-8", "replace")
        try:
            details = "；".join(e.get("detail") or e.get("title") or "" for e in json.loads(body)["errors"])
        except (ValueError, KeyError, TypeError):
            details = body[:300]
        if not needed:
            print(f"（{path.split('/')[-1]} 没查到，返回 {error.code}：{details}）")
            return {"data": []}
        sys.exit(f"::error::App Store Connect 返回 {error.code}：{details}")


def show_uploads(app_id, token):
    """最近几次上传，苹果收到以后怎么样了。查不到就算了，不耽误后面的。"""
    uploads = get(f"apps/{app_id}/buildUploads", {"limit": 50}, token, needed=False)["data"]
    when = lambda item: item["attributes"].get("uploadedDate") or item["attributes"].get("createdDate") or ""
    print("== 最近几次上传")
    for item in sorted(uploads, key=when, reverse=True)[:3]:
        a = item["attributes"]
        state = a.get("state") or {}
        name = state.get("state") if isinstance(state, dict) else state
        print(f"  {a.get('cfBundleShortVersionString')} ({a.get('cfBundleVersion')})  {UPLOADS.get(name, name)}  [{when(item)}，{name}]")
        for kind, title in (("errors", "错误"), ("warnings", "警告"), ("infos", "说明")):
            for note in (state.get(kind) or [] if isinstance(state, dict) else []):
                # 日志是公开的：团队编号（十位大写字母和数字）抹掉
                text = re.sub(r"\b[A-Z0-9]{10}\b", "……", f"{note.get('code')} {note.get('description')}")
                print(f"    {title}：{text}")


def main():
    key_path, bundle_id = sys.argv[1], sys.argv[2]
    token = make_token(key_path, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])

    apps = get("apps", {"filter[bundleId]": bundle_id, "limit": 5}, token)["data"]
    apps = [app for app in apps if app["attributes"].get("bundleId") == bundle_id]
    if not apps:
        sys.exit(f"::error::App Store Connect 里没有 bundle ID 是 {bundle_id} 的 App")
    app = apps[0]
    print(f"App：{app['attributes'].get('name')}（{bundle_id}）")
    show_uploads(app["id"], token)
    print("== 版本列表")

    result = get("builds", {"filter[app]": app["id"], "sort": "-uploadedDate", "limit": 10,
                            "include": "buildBetaDetail,preReleaseVersion"}, token)
    included = {(item["type"], item["id"]): item.get("attributes", {}) for item in result.get("included", [])}

    def related(build, name):
        link = (build.get("relationships", {}).get(name, {}) or {}).get("data")
        return included.get((link["type"], link["id"]), {}) if link else {}

    builds = result["data"]
    if not builds:
        print("还没有版本：刚传上去的要过几分钟才会出现在这里")
        return
    for build in builds:
        attributes = build["attributes"]
        version = related(build, "preReleaseVersion").get("version", "?")
        state = attributes.get("processingState", "?")
        testing = related(build, "buildBetaDetail").get("internalBuildState")
        line = f"{version} ({attributes.get('version')})  {PROCESSING.get(state, state)}"
        if testing:
            line += f" · {TESTING.get(testing, testing)}"
        if attributes.get("expired"):
            line += " · 已过期"
        print(f"{line}  [上传于 {attributes.get('uploadedDate')}，{state}/{testing}]")


if __name__ == "__main__":
    main()
