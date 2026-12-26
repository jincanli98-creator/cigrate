"""查 App Store 的商店页填了哪些、还缺哪些。只读，不改任何东西。

仓库是公开的，运行日志谁都能看：所以只写「填了」「还空着」和有几张图，不把填的内容（联系方式、网址这些）打印出来。
隐私问卷（App Privacy）和欧盟的经营者声明苹果不让从这里读，要到网页上看。

用法：python store_status.py <AuthKey.p8> <bundle ID>，环境变量 ASC_KEY_ID、ASC_ISSUER_ID。
"""
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

from testflight_status import make_token

API = "https://api.appstoreconnect.apple.com/"


def get(path, token, **query):
    """读一样东西；读不到（没建过、没权限）是 None，不停下来。"""
    url = API + path + ("?" + urllib.parse.urlencode(query) if query else "")
    request = urllib.request.Request(url, headers={"Authorization": f"Bearer {token}"})
    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.loads(response.read()).get("data")
    except urllib.error.HTTPError as error:
        if error.code not in (403, 404, 409):
            print(f"  （{path.split('/')[-1]} 读不到：{error.code}）")
        return None


def mark(value):
    return "填了" if value not in (None, "", [], {}) else "还空着"


def attributes(item):
    return (item or {}).get("attributes") or {}


def main():
    key_path, bundle_id = sys.argv[1], sys.argv[2]
    token = make_token(key_path, os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
    apps = [app for app in get("v1/apps", token, **{"filter[bundleId]": bundle_id}) or []
            if attributes(app).get("bundleId") == bundle_id]
    if not apps:
        sys.exit(f"::error::App Store Connect 里没有 bundle ID 是 {bundle_id} 的 App")
    app = apps[0]["id"]

    print("== App 信息")
    print("  内容版权声明：", mark(attributes(apps[0]).get("contentRightsDeclaration")))
    for info in get(f"v1/apps/{app}/appInfos", token) or []:
        category = get(f"v1/appInfos/{info['id']}/primaryCategory", token)
        print("  分类：", (category or {}).get("id") or "还空着")
        rating = attributes(get(f"v1/appInfos/{info['id']}/ageRatingDeclaration", token))
        answered = [name for name, value in rating.items() if value is not None]
        print(f"  年龄分级问卷：答了 {len(answered)} 题，共 {len(rating)} 题")
        for one in get(f"v1/appInfos/{info['id']}/appInfoLocalizations", token) or []:
            a = attributes(one)
            print(f"  [{a.get('locale')}] 名称 {mark(a.get('name'))} · 副标题 {mark(a.get('subtitle'))}"
                  f" · 隐私政策网址 {mark(a.get('privacyPolicyUrl'))}")

    print("== 商店里的版本")
    versions = get(f"v1/apps/{app}/appStoreVersions", token, limit=3) or []
    if not versions:
        print("  还没建过")
    for version in versions:
        a = attributes(version)
        print(f"  {a.get('versionString')}：{a.get('appVersionState') or a.get('appStoreState')}"
              f" · 版权 {mark(a.get('copyright'))}")
        build = get(f"v1/appStoreVersions/{version['id']}/build", token)
        print("  选了哪个安装包：", mark(build))
        review = attributes(get(f"v1/appStoreVersions/{version['id']}/appStoreReviewDetail", token))
        print("  审核用的联系人：", mark(review.get("contactEmail")), "· 给审核员的说明：", mark(review.get("notes")))
        for one in get(f"v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations", token) or []:
            b = attributes(one)
            pictures = 0
            for group in get(f"v1/appStoreVersionLocalizations/{one['id']}/appScreenshotSets", token) or []:
                pictures += len(get(f"v1/appScreenshotSets/{group['id']}/appScreenshots", token) or [])
            print(f"  [{b.get('locale')}] 介绍 {mark(b.get('description'))} · 关键词 {mark(b.get('keywords'))}"
                  f" · 支持网址 {mark(b.get('supportUrl'))} · 截图 {pictures} 张")

    print("== 价格和地区")
    print("  价格：", mark(get(f"v1/apps/{app}/appPriceSchedule", token)))
    print("  在哪些地区卖：", mark(get(f"v1/apps/{app}/appAvailabilityV2", token)))

    print("== 测试版在手机上用得怎么样（苹果记的，要过一阵才有数）")
    for build in get("v1/builds", token, **{"filter[app]": app, "sort": "-uploadedDate", "limit": 8}) or []:
        counts = {}
        for group in get(f"v1/builds/{build['id']}/metrics/betaBuildUsages", token) or []:
            for point in group.get("dataPoints") or []:
                for name, value in (point.get("values") or {}).items():
                    counts[name] = counts.get(name, 0) + (value or 0)
        words = " · ".join(f"{text} {counts[name]}" for name, text in
                           [("installCount", "装过"), ("sessionCount", "打开"), ("crashCount", "闪退"),
                            ("feedbackCount", "反馈")] if name in counts)
        print(f"  ({attributes(build).get('version')}) {words or '还没有数'}")

    print("== TestFlight 外部测试（给外人试，要先过一次苹果的测试版审核）")
    groups = get(f"v1/apps/{app}/betaGroups", token) or []
    outside = [g for g in groups if not attributes(g).get("isInternalGroup")]
    print(f"  外部测试组：{len(outside)} 个，内部测试组：{len(groups) - len(outside)} 个")
    detail = attributes(get(f"v1/apps/{app}/betaAppReviewDetail", token))
    print("  测试版审核用的联系人：", mark(detail.get("contactEmail")))
    for one in get(f"v1/apps/{app}/betaAppLocalizations", token) or []:
        a = attributes(one)
        print(f"  [{a.get('locale')}] 测试说明 {mark(a.get('description'))} · 反馈邮箱 {mark(a.get('feedbackEmail'))}")


if __name__ == "__main__":
    main()
