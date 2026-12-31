"""把商店页要填的东西填进 App Store Connect（手动触发的 store-fill 流程用）。

填的是 store/page.toml 里写了的：两种语言的名称、副标题、介绍、关键词、推广文字、几个网址、截图，
分类、年龄分级问卷、内容版权、版权、给审核员的说明、在哪些地区上架；带 --build=第几版 的话，再给这个版本选上那个安装包。
不建内购商品，不交审核（头一回交审核只能在网页上点）。
版权上的名字、审核联系人不写在仓库里：照用户另一个 App（page.toml 的 copy_from）已经填过的抄，
只在这边还空着的时候抄，抄的内容不打印。

仓库是公开的，运行日志谁都能看：只写「一样」「改了」「新建了」和几张图、几个地区，不打印填的内容。
苹果退回来的错误：带着联系人、版权的那几次只印错误的代号，别的连苹果给的说明一起印。

用法：python store_fill.py <AuthKey.p8> <bundle ID> <page.toml> [--write] [--build=第几版]
不带 --write 只比不写。环境变量 ASC_KEY_ID、ASC_ISSUER_ID。
"""
import hashlib
import json
import os
import pathlib
import re
import sys
import time
import tomllib
import urllib.error
import urllib.parse
import urllib.request

from testflight_status import make_token

API = "https://api.appstoreconnect.apple.com/"
# 苹果早先的年龄问卷写法：新的不收的话换成这个再试一次
OLD_ANSWER = {"INFREQUENT": "INFREQUENT_OR_MILD", "FREQUENT": "FREQUENT_OR_INTENSE"}
CONTACT = ("contactFirstName", "contactLastName", "contactPhone", "contactEmail")
# 这几种状态的版本还能改；别的（在审核、已上架）不动
EDITABLE = {"PREPARE_FOR_SUBMISSION", "READY_FOR_REVIEW", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED",
            "INVALID_BINARY"}
# 版权上的名字：去掉开头、结尾的 ©、年份、All rights reserved
LEAD = re.compile(r"^(\s*(©|\(c\)|copyright|\d{4}(\s*[-–]\s*\d{4})?)[\s,.]*)+", re.I)
TAIL = re.compile(r"([\s,.]*(©|\(c\)|all rights reserved|\d{4}))+[\s,.]*$", re.I)
RELEASE = {"MANUAL": "等你自己点「发布」", "AFTER_APPROVAL": "批准了就自动上架", "SCHEDULED": "到定好的时间上架"}


class Refused(Exception):
    """苹果没收下。"""

    def __init__(self, status, words):
        super().__init__(f"{status} {words}")
        self.status = status


class Apple:
    def __init__(self, key_path):
        self.key_path = key_path
        self.token, self.made = None, 0.0

    def _auth(self):
        # 一个令牌管十分钟，八分钟换一个
        if self.token is None or time.time() - self.made > 480:
            self.token = make_token(self.key_path, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
            self.made = time.time()
        return self.token

    def call(self, method, path, body=None, query=None, secret=False):
        url = path if path.startswith("https://") else API + path
        if query:
            url += "?" + urllib.parse.urlencode(query)
        data = json.dumps(body).encode("utf-8") if body is not None else None
        request = urllib.request.Request(url, data=data, method=method, headers={
            "Authorization": f"Bearer {self._auth()}", "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(request, timeout=60) as response:
                raw = response.read()
                return json.loads(raw) if raw else {}
        except urllib.error.HTTPError as error:
            raw = error.read().decode("utf-8", "replace")
            try:
                errors = json.loads(raw).get("errors") or []
            except ValueError:
                errors = []
            words = []
            for e in errors:
                text = e.get("code") or e.get("title") or ""
                where = ((e.get("source") or {}).get("pointer") or "").rstrip("/").split("/")[-1]
                if where:
                    text += f"（{where}）"
                if not secret and e.get("detail"):
                    text += "：" + e["detail"][:300]
                words.append(text)
            if not words and not secret:
                words.append(raw[:200])
            raise Refused(error.code, "；".join(words)) from None

    def one(self, path, **query):
        """读一样东西；没有（没建过）是 None。"""
        try:
            return self.call("GET", path, query=query or None).get("data")
        except Refused as e:
            if e.status in (404, 409):
                return None
            raise

    def all(self, path, **query):
        """读一列东西，翻完所有页。"""
        query.setdefault("limit", 200)
        result = self.call("GET", path, query=query)
        items = list(result.get("data") or [])
        following = (result.get("links") or {}).get("next")
        while following:
            result = self.call("GET", following)
            items += result.get("data") or []
            following = (result.get("links") or {}).get("next")
        return items


def ref(kind, ident):
    return {"data": {"type": kind, "id": ident}}


def attrs(item):
    return (item or {}).get("attributes") or {}


def text(value):
    """toml 里三个引号的字：头尾的空行去掉。"""
    return value.strip() if isinstance(value, str) else value


class Other:
    """用户的另一个 App：版权上的名字、审核联系人照它已经填过的抄。抄的东西不打印。"""

    def __init__(self, apple, bundle_id):
        self.copyright, self.contact, self.names = None, {}, []
        if not bundle_id:
            return
        found = [a for a in apple.all("v1/apps", **{"filter[bundleId]": bundle_id})
                 if attrs(a).get("bundleId") == bundle_id]
        if not found:
            print("  另一个 App：这个账号里没找到")
            return
        other = found[0]
        self.names = [attrs(other).get("name") or ""]
        versions = apple.all(f"v1/apps/{other['id']}/appStoreVersions", limit=50)
        versions.sort(key=lambda v: attrs(v).get("createdDate") or "", reverse=True)
        for version in versions:
            if not self.copyright and attrs(version).get("copyright"):
                self.copyright = attrs(version)["copyright"]
            if not self.contact:
                review = attrs(apple.one(f"v1/appStoreVersions/{version['id']}/appStoreReviewDetail"))
                if review.get("contactEmail") and review.get("contactPhone"):
                    self.contact = {k: review[k] for k in CONTACT if review.get(k)}
            if self.copyright and self.contact:
                break
        print(f"  另一个 App：版权那一行{'有' if self.copyright else '没写'}，"
              f"审核联系人{'有' if self.contact else '没填'}")

    def holder(self):
        """版权上的名字（去掉 ©、年份）。写的是那个 App 自己的名字的话不算：那不是这个 App 的。"""
        if not self.copyright:
            return None
        name = TAIL.sub("", LEAD.sub("", self.copyright)).strip(" ,.")
        squash = lambda s: re.sub(r"\s+", "", s).lower()
        if not name or any(n and squash(n) in squash(name) for n in self.names + ["OneScroll", "一滑长图"]):
            return None
        return name


class Job:
    def __init__(self, apple, write):
        self.apple, self.write = apple, write
        self.failed = 0
        self.uploaded = []

    def put(self, what, same, action, new=False, secret=False):
        """一样就不动；只比不写的时候说一声要改；写的时候改了，没改成记下来。"""
        if same:
            print(f"  {what}：一样")
            return None
        if not self.write:
            print(f"  {what}：{'要新建' if new else '要改'}")
            return None
        try:
            result = action()
        except Refused as e:
            print(f"::warning::{what}：没填进去，苹果说 {e}")
            self.failed += 1
            return None
        print(f"  {what}：{'新建了' if new else '改了'}")
        return result if result is not None else True

    # ---- App 本身

    def rights(self, app, want):
        if "content_rights" not in want:
            return
        self.put("内容版权声明", attrs(app).get("contentRightsDeclaration") == want["content_rights"],
                 lambda: self.apple.call("PATCH", f"v1/apps/{app['id']}", {"data": {
                     "type": "apps", "id": app["id"],
                     "attributes": {"contentRightsDeclaration": want["content_rights"]}}}))

    def categories(self, info, want):
        if "primary_category" not in want:
            return
        first = (self.apple.one(f"v1/appInfos/{info['id']}/primaryCategory") or {}).get("id")
        second = (self.apple.one(f"v1/appInfos/{info['id']}/secondaryCategory") or {}).get("id")
        wanted = (want["primary_category"], want.get("secondary_category"))
        relations = {"primaryCategory": ref("appCategories", wanted[0])}
        if wanted[1]:
            relations["secondaryCategory"] = ref("appCategories", wanted[1])
        self.put("分类（主要、次要）", (first, second) == wanted,
                 lambda: self.apple.call("PATCH", f"v1/appInfos/{info['id']}", {"data": {
                     "type": "appInfos", "id": info["id"], "relationships": relations}}))

    def age_rating(self, info, want):
        if not want:
            return
        form = self.apple.one(f"v1/appInfos/{info['id']}/ageRatingDeclaration")
        if not form:
            print("::warning::年龄分级问卷：苹果那边找不到这一份")
            self.failed += 1
            return
        have = attrs(form)
        differ = {k: v for k, v in want.items() if have.get(k) not in (v, OLD_ANSWER.get(v, v))}

        def send():
            body = lambda answers: {"data": {"type": "ageRatingDeclarations", "id": form["id"], "attributes": answers}}
            try:
                return self.apple.call("PATCH", f"v1/ageRatingDeclarations/{form['id']}", body(differ))
            except Refused:
                older = {k: OLD_ANSWER.get(v, v) if isinstance(v, str) else v for k, v in differ.items()}
                return self.apple.call("PATCH", f"v1/ageRatingDeclarations/{form['id']}", body(older))

        self.put(f"年龄分级问卷（这边写了 {len(want)} 题，跟苹果那边不一样的 {len(differ)} 题）", not differ, send)

    def info_words(self, info, locale, words):
        """名称、副标题、隐私政策网址：挂在 App 信息上，不跟版本走。"""
        want = {"name": words.get("name"), "subtitle": words.get("subtitle"),
                "privacyPolicyUrl": words.get("privacy_url")}
        want = {k: v for k, v in want.items() if v is not None}
        what = f"[{locale}] 名称、副标题、隐私政策网址"
        here = [one for one in self.apple.all(f"v1/appInfos/{info['id']}/appInfoLocalizations")
                if attrs(one).get("locale") == locale]
        if here:
            have = attrs(here[0])
            differ = {k: v for k, v in want.items() if (have.get(k) or "") != v}
            self.put(what, not differ, lambda: self.apple.call("PATCH", f"v1/appInfoLocalizations/{here[0]['id']}", {
                "data": {"type": "appInfoLocalizations", "id": here[0]["id"], "attributes": differ}}))
        else:
            self.put(what, False, lambda: self.apple.call("POST", "v1/appInfoLocalizations", {"data": {
                "type": "appInfoLocalizations", "attributes": {"locale": locale, **want},
                "relationships": {"appInfo": ref("appInfos", info["id"])}}}), new=True)

    # ---- 这一个版本

    def copyright(self, version, want, other):
        if "copyright_year" not in want:
            return
        if attrs(version).get("copyright"):
            print("  版权：已经填了，不动它")
            return
        holder = other.holder()
        if not holder:
            print("::warning::版权：另一个 App 上没有能照着写的名字，这一格空着，等用户定")
            return
        line = f"{want['copyright_year']} {holder}"
        self.put("版权（年份 + 另一个 App 版权上的名字）", False,
                 lambda: self.apple.call("PATCH", f"v1/appStoreVersions/{version['id']}", {"data": {
                     "type": "appStoreVersions", "id": version["id"], "attributes": {"copyright": line}}},
                     secret=True), secret=True)

    def version_words(self, version, locale, words):
        """介绍、关键词、推广文字、支持网址、营销网址：挂在版本上。返回这一种语言的那一份（没有就是 None）。"""
        names = {"description": "description", "keywords": "keywords", "promotionalText": "promotional_text",
                 "supportUrl": "support_url", "marketingUrl": "marketing_url"}
        want = {k: text(words[v]) for k, v in names.items() if v in words}
        what = f"[{locale}] 介绍、关键词、推广文字、网址"
        here = [one for one in self.apple.all(f"v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")
                if attrs(one).get("locale") == locale]
        if here:
            have = attrs(here[0])
            differ = {k: v for k, v in want.items() if (have.get(k) or "").strip() != v}
            self.put(what, not differ, lambda: self.apple.call(
                "PATCH", f"v1/appStoreVersionLocalizations/{here[0]['id']}", {"data": {
                    "type": "appStoreVersionLocalizations", "id": here[0]["id"], "attributes": differ}}))
            return here[0]
        made = self.put(what, False, lambda: self.apple.call("POST", "v1/appStoreVersionLocalizations", {"data": {
            "type": "appStoreVersionLocalizations", "attributes": {"locale": locale, **want},
            "relationships": {"appStoreVersion": ref("appStoreVersions", version["id"])}}}), new=True)
        return made.get("data") if isinstance(made, dict) else None

    def screenshots(self, locale, place, names, folder, display):
        local = []
        for name in names:
            data = (folder / name).read_bytes()
            local.append((name, data, hashlib.md5(data).hexdigest()))
        what = f"[{locale}] 截图 {len(local)} 张"
        if place is None:
            print(f"  {what}：这一种语言的版本信息还没有，先不传")
            return
        groups = self.apple.all(f"v1/appStoreVersionLocalizations/{place['id']}/appScreenshotSets")
        group = next((g for g in groups if attrs(g).get("screenshotDisplayType") == display), None)
        have = self.apple.all(f"v1/appScreenshotSets/{group['id']}/appScreenshots") if group else []
        if [(attrs(h).get("fileName"), attrs(h).get("sourceFileChecksum")) for h in have] == \
                [(name, checksum) for name, _, checksum in local]:
            print(f"  {what}：一样")
            return
        if not self.write:
            print(f"  {what}：要{'换掉' if have else '传上去'}（苹果那边现在 {len(have)} 张）")
            return
        try:
            if group is None:
                group = self.apple.call("POST", "v1/appScreenshotSets", {"data": {
                    "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": display},
                    "relationships": {"appStoreVersionLocalization": ref("appStoreVersionLocalizations", place["id"])}}}
                )["data"]
            for old in have:
                self.apple.call("DELETE", f"v1/appScreenshots/{old['id']}")
            ids = [self.upload(group["id"], name, data, checksum) for name, data, checksum in local]
        except Refused as e:
            print(f"::warning::{what}：没传成，苹果说 {e}")
            self.failed += 1
            return
        self.uploaded += [(locale, group["id"], ids)]
        print(f"  {what}：传上去了，苹果还要处理一会儿")

    def upload(self, group_id, name, data, checksum):
        """一张图：先跟苹果要上传的地方，把图分块传过去，再告诉苹果传完了。"""
        made = self.apple.call("POST", "v1/appScreenshots", {"data": {
            "type": "appScreenshots", "attributes": {"fileName": name, "fileSize": len(data)},
            "relationships": {"appScreenshotSet": ref("appScreenshotSets", group_id)}}})["data"]
        for step in attrs(made).get("uploadOperations") or []:
            part = data[step["offset"]: step["offset"] + step["length"]]
            headers = {h["name"]: h["value"] for h in step.get("requestHeaders") or []}
            request = urllib.request.Request(step["url"], data=part, method=step.get("method") or "PUT", headers=headers)
            try:
                with urllib.request.urlopen(request, timeout=120) as response:
                    response.read()
            except urllib.error.HTTPError as error:
                raise Refused(error.code, f"传图的时候断了（{name}）") from None
        self.apple.call("PATCH", f"v1/appScreenshots/{made['id']}", {"data": {
            "type": "appScreenshots", "id": made["id"],
            "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
        return made["id"]

    def review(self, version, want, other):
        """给审核员的说明、不用登录；联系人这边还空着的话，照另一个 App 的抄。"""
        if "review_notes" not in want:
            return
        detail = self.apple.one(f"v1/appStoreVersions/{version['id']}/appStoreReviewDetail")
        have = attrs(detail)
        change = {}
        if (have.get("notes") or "").strip() != text(want["review_notes"]):
            change["notes"] = text(want["review_notes"])
        if have.get("demoAccountRequired") is not False:
            change["demoAccountRequired"] = False
        what, secret = "给审核员的说明、不用登录", False
        if not any(have.get(k) for k in CONTACT):
            if other.contact:
                change.update(other.contact)
                what, secret = what + "、联系人（照另一个 App 的）", True
            else:
                print("::warning::审核联系人：这边空着，另一个 App 上也没有，等用户在网页上填")
        if detail:
            self.put(what, not change, lambda: self.apple.call("PATCH", f"v1/appStoreReviewDetails/{detail['id']}", {
                "data": {"type": "appStoreReviewDetails", "id": detail["id"], "attributes": change}},
                secret=secret), secret=secret)
        else:
            self.put(what, False, lambda: self.apple.call("POST", "v1/appStoreReviewDetails", {"data": {
                "type": "appStoreReviewDetails", "attributes": change,
                "relationships": {"appStoreVersion": ref("appStoreVersions", version["id"])}}}, secret=secret),
                new=True, secret=secret)

    def build(self, version, app, number):
        """给这个版本选安装包（第几版，就是 CFBundleVersion）。苹果还没处理好的不选。"""
        what = f"安装包（{attrs(version).get('versionString')} ({number})）"
        found = self.apple.all("v1/builds", **{"filter[app]": app["id"], "filter[version]": number,
                                               "filter[preReleaseVersion.version]": attrs(version).get("versionString")})
        if not found:
            print(f"::warning::{what}：苹果那边还没有这一版（刚传上去的要过一会儿才有）")
            self.failed += 1
            return
        build = found[0]
        state = attrs(build).get("processingState")
        if state != "VALID":
            print(f"::warning::{what}：苹果还没处理好（{state}），先不选")
            self.failed += 1
            return
        current = self.apple.one(f"v1/appStoreVersions/{version['id']}/build")
        self.put(what, (current or {}).get("id") == build["id"],
                 lambda: self.apple.call("PATCH", f"v1/appStoreVersions/{version['id']}/relationships/build",
                                         {"data": {"type": "builds", "id": build["id"]}}))

    # ---- 在哪些地区上架

    def territories(self, app, want):
        if "leave_out" not in want:
            return
        leave_out = set(want["leave_out"])
        every = sorted(t["id"] for t in self.apple.all("v1/territories"))
        what = f"上架地区（一共 {len(every)} 个，不上的：{'、'.join(sorted(leave_out)) or '没有'}）"
        current = self.apple.one(f"v1/apps/{app['id']}/appAvailabilityV2")
        if current:
            rows = self.apple.all(f"v2/appAvailabilities/{current['id']}/territoryAvailabilities", include="territory")
            where = lambda row: ((row.get("relationships") or {}).get("territory") or {}).get("data", {}).get("id")
            wrong = [row for row in rows if attrs(row).get("available") != (where(row) not in leave_out)]
            listed = {where(row) for row in rows}
            if set(every) - listed:
                print(f"  （苹果那边少了 {len(set(every) - listed)} 个地区，要到网页上看）")

            def fix():
                for row in wrong:
                    self.apple.call("PATCH", f"v1/territoryAvailabilities/{row['id']}", {"data": {
                        "type": "territoryAvailabilities", "id": row["id"],
                        "attributes": {"available": where(row) not in leave_out}}})
                return True

            self.put(what + f"，要改的 {len(wrong)} 个", not wrong, fix)
            return
        local = lambda t: "${" + t + "}"
        body = {
            "data": {
                "type": "appAvailabilities",
                "attributes": {"availableInNewTerritories": bool(want.get("available_in_new_territories", True))},
                "relationships": {
                    "app": ref("apps", app["id"]),
                    "territoryAvailabilities": {"data": [{"type": "territoryAvailabilities", "id": local(t)}
                                                         for t in every]}}},
            "included": [{"type": "territoryAvailabilities", "id": local(t),
                          "attributes": {"available": t not in leave_out},
                          "relationships": {"territory": ref("territories", t)}} for t in every]}
        self.put(what, False, lambda: self.apple.call("POST", "v2/appAvailabilities", body), new=True)

    # ---- 最后读回来看看

    def read_back(self, info, version):
        print("== 读回来看看")
        rating = attrs(self.apple.one(f"v1/appInfos/{info['id']}")).get("appStoreAgeRating")
        print("  年龄分级算出来是：", rating or "（还没算出来）")
        release = attrs(self.apple.one(f"v1/appStoreVersions/{version['id']}")).get("releaseType")
        print("  批准以后：", RELEASE.get(release, release or "（没设）"))
        if not self.uploaded:
            return
        waiting = {i for _, _, ids in self.uploaded for i in ids}
        states, problems = {}, []
        deadline = time.time() + 240
        while waiting and time.time() < deadline:
            time.sleep(10)
            for one in sorted(waiting):
                state = attrs(self.apple.one(f"v1/appScreenshots/{one}")).get("assetDeliveryState") or {}
                states[one] = state.get("state")
                if state.get("state") in ("COMPLETE", "FAILED"):
                    waiting.discard(one)
                    if state.get("state") == "FAILED":
                        problems += [e.get("code") or e.get("description") or "" for e in state.get("errors") or []]
        done = sum(1 for s in states.values() if s == "COMPLETE")
        failed = sum(1 for s in states.values() if s == "FAILED")
        print(f"  截图：处理好了 {done} 张，失败 {failed} 张，还在处理 {len(waiting)} 张"
              + (f"（失败的原因：{'；'.join(sorted(set(problems)))}）" if problems else ""))
        if failed:
            self.failed += 1
        # 照 page.toml 里的先后排一遍
        for locale, group, ids in self.uploaded:
            try:
                self.apple.call("PATCH", f"v1/appScreenshotSets/{group}/relationships/appScreenshots",
                                {"data": [{"type": "appScreenshots", "id": i} for i in ids]})
            except Refused as e:
                print(f"::warning::[{locale}] 截图的先后没排上，苹果说 {e}")


def main():
    key_path, bundle_id, page_path = sys.argv[1], sys.argv[2], pathlib.Path(sys.argv[3])
    write = "--write" in sys.argv[4:]
    number = next((a.split("=", 1)[1] for a in sys.argv[4:] if a.startswith("--build=")), "").strip()
    page = tomllib.loads(page_path.read_text(encoding="utf-8"))
    folder = page_path.parent / "shots"
    apple = Apple(key_path)
    job = Job(apple, write)
    print("== 真的写进去" if write else "== 只比不写：下面说「要改」「要新建」的都还没动")

    found = [a for a in apple.all("v1/apps", **{"filter[bundleId]": bundle_id}) if attrs(a).get("bundleId") == bundle_id]
    if not found:
        sys.exit(f"::error::App Store Connect 里没有 bundle ID 是 {bundle_id} 的 App")
    app = found[0]
    wanted = page.get("app", {})
    version_page = page.get("version", {})
    locales = page.get("locale", {})

    print("== App 信息")
    job.rights(app, wanted)
    infos = apple.all(f"v1/apps/{app['id']}/appInfos")
    open_infos = [i for i in infos if (attrs(i).get("state") or attrs(i).get("appStoreState"))
                  not in ("READY_FOR_DISTRIBUTION", "READY_FOR_SALE", "REPLACED_WITH_NEW_INFO")]
    info = (open_infos or infos)[0]
    job.categories(info, wanted)
    job.age_rating(info, page.get("age_rating", {}))
    for locale, words in locales.items():
        job.info_words(info, locale, words)

    print(f"== 版本 {version_page.get('string')}")
    versions = apple.all(f"v1/apps/{app['id']}/appStoreVersions",
                         **{"filter[versionString]": version_page["string"], "filter[platform]": "IOS"})
    if not versions:
        sys.exit(f"::error::商店里还没有 {version_page['string']} 这个版本，要先在网页上建")
    version = versions[0]
    state = attrs(version).get("appVersionState") or attrs(version).get("appStoreState")
    print("  状态：", state)
    if state not in EDITABLE and attrs(version).get("appStoreState") not in EDITABLE:
        sys.exit("::error::这个版本现在不能改（在审核或者已经上架了），什么都没动")
    other = Other(apple, version_page.get("copy_from"))
    job.copyright(version, version_page, other)
    for locale, words in locales.items():
        place = job.version_words(version, locale, words)
        if words.get("screenshots"):
            job.screenshots(locale, place, words["screenshots"], folder, version_page.get("display", "APP_IPHONE_61"))
    job.review(version, version_page, other)
    if number:
        job.build(version, app, number)

    print("== 在哪些地区上架")
    job.territories(app, wanted)

    job.read_back(info, version)
    if job.failed:
        sys.exit(f"::error::有 {job.failed} 样没填进去，看上面的说明")
    print("== 都好了" if write else "== 比完了，什么都没动")


if __name__ == "__main__":
    main()
