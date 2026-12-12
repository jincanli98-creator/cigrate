"""删掉之前云端打包留下的开发证书。

每次打包都在一台全新的临时 Mac 上，Xcode 用 API 密钥自动签名时会新建一张开发证书
（名字是「Created via API」）。私钥随那台机器一起消失，证书却留在账户里，攒到上限后再打包就会报
「Your account has reached the maximum number of certificates」。所以打包前先把它们删掉。
只删开发证书，不碰发布证书（上传 TestFlight 用的是云端管理的发布证书）。

用法：python revoke_dev_certs.py <AuthKey.p8>，环境变量 ASC_KEY_ID、ASC_ISSUER_ID。
出错只打印警告、不让整个流程失败：证书没满的话照样能打包。
"""
import json
import os
import sys
import time
import urllib.request

import jwt  # PyJWT

API = "https://api.appstoreconnect.apple.com/v1"
DEVELOPMENT_TYPES = {"DEVELOPMENT", "IOS_DEVELOPMENT"}


def make_token(key_path, key_id, issuer):
    now = int(time.time())
    with open(key_path, encoding="utf-8") as f:
        key = f.read()
    return jwt.encode({"iss": issuer, "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"},
                      key, algorithm="ES256", headers={"kid": key_id, "typ": "JWT"})


def call(method, url, token):
    request = urllib.request.Request(url, method=method, headers={"Authorization": f"Bearer {token}"})
    with urllib.request.urlopen(request, timeout=30) as response:
        body = response.read()
        return json.loads(body) if body else None


def is_leftover(cert):
    attributes = cert.get("attributes", {})
    names = f"{attributes.get('name') or ''} {attributes.get('displayName') or ''}"
    return attributes.get("certificateType") in DEVELOPMENT_TYPES and "Created via API" in names


def main():
    token = make_token(sys.argv[1], os.environ["ASC_KEY_ID"], os.environ["ASC_ISSUER_ID"])
    certs = call("GET", f"{API}/certificates?limit=200", token)["data"]
    leftovers = [c for c in certs if is_leftover(c)]
    print(f"账户里共 {len(certs)} 张证书，其中 {len(leftovers)} 张是以前打包留下的开发证书")
    for cert in leftovers:
        call("DELETE", f"{API}/certificates/{cert['id']}", token)
        print(f"  已删除 {cert['attributes'].get('certificateType')} 证书 {cert['id']}"
              f"（到期 {cert['attributes'].get('expirationDate')}）")


if __name__ == "__main__":
    try:
        main()
    except Exception as error:  # 网络、权限之类的问题：只提醒，不挡打包
        print(f"::warning::没能清理旧的开发证书：{error}")
