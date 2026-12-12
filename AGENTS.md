# Cigrate（iOS 戒烟 App，名字暂定）

用模拟抽烟代替真烟：想抽的时候打开 App，用打火机点一根虚拟的烟，抽完记一次「忍住了」。
要靠动效和手感（烟雾、火苗、震动）做得比同类好，再加打卡。目标是上架 App Store，定位是戒烟。

纯 SwiftUI + Swift 6，只用系统框架，不加第三方依赖，iOS 17+，只做 iPhone 竖屏、只有深色。
数据只存在手机上，没有服务器。开发流程沿用「一滑长图」（`E:\截长图\changtu`）那一套。

## 第一版做什么

- 一个打火机加一根烟，走完整流程：点火、吸、弹灰、掐灭。
- 「忍住一根」打卡、没抽真烟的天数、省了多少钱。抽了真烟只记一笔，别的记录不清零。
- 每次抽完问一句「现在还想抽吗」。回答攒下来，用来看模拟抽烟到底有没有用。

放到第二版：锁屏小组件、手表、更多打火机皮肤和内购（StoreKit 2 一次性买断，不放广告）、
「此刻多少人也在忍」（要后端）。

## 还没定的

- **名字和 bundle ID**：`Cigrate`、`com.cigrate.app` 是暂定的（`app/gen_project.py` 里的 `BUNDLE_ID`、
  `Info.plist` 和 `InfoPlist.xcstrings` 里的 `CFBundleDisplayName`）。bundle ID 在 App Store Connect 建好 App
  以后不能改，建之前要定下来。
- **图标**：`Assets.xcassets/AppIcon.appiconset/icon.png` 是占位的。
- **「抽一根」的画面**：`RitualView.swift` 里的 `CigaretteCanvas` 是占位的色块，「点火」只是一个按钮。
  等 `prototype/` 里的动效定了，照着重写画面和打火机；流程、记录、参数不用动。

## 目录

- `prototype/`：浏览器动效原型（Canvas 2D 加粒子，不用着色器）。手感先在这里调，再照着写 Swift。
  运行：`python -m http.server 8765 --bind 127.0.0.1 --directory prototype`，打开 http://127.0.0.1:8765 。
- `core/`：Swift 包 `CigrateCore`，只有数值和记录的逻辑，不碰界面：
  `Tuning`（手感参数）、`Cigarette`（一根烟烧到哪了）、`Journal`（记录和统计）。有测试。
  源码直接编进 App，不走 SPM。
- `app/`：App 本体（`Cigrate/`）。`Store` 管存盘，`RitualView` 抽一根，`StatsView` 记录，`SettingsView` 设置，
  `TuningView` 调参面板（只有测试版有）。

## 编译

没有 Mac：只在 GitHub Actions（`runs-on: xcode-27`）上编译。

- `core-test.yml`：跑 `core/` 的测试。
- `app-build.yml`：检查文字、检查工程文件是不是最新的，然后不签名编译。
- `app-preview.yml`：在云端模拟器里把每个画面截成图，再录一小段「抽一根」的视频，作为附件上传。
  看界面先看这个。新加画面时在 `AppInfo.swift` 的 `PreviewScreen` 里加一项，流程文件的循环里也加上。
- `app-testflight.yml`：手动触发，签名后传 TestFlight，build 号 = run 号。别和「一滑长图」的上传同时跑。

`project.pbxproj` 由 `app/gen_project.py` 生成（文件列表、版本号、bundle ID、最低系统都在脚本里）。
加删 Swift 文件后运行 `python3 app/gen_project.py` 重新生成，别手改。

震动、对麦克风吹气、甩手机在模拟器里没有，只能传 TestFlight 在真机上试。

## 写代码

- **原型和 Swift 一一对应**：`Tuning` 的参数名、单位、默认值跟 `prototype/proto.js` 里的 `P` 一样，
  `Cigarette.step` 的算法跟原型的 `update` 一样。改一边要改另一边。长度的单位是原型画面里的像素
  （原型画面宽 390，等于 iPhone 上的点）。
- **调参面板**：手感参数都放进 `Tuning`，在 `TuningView` 里加滑块。真机上试好了用「复制数值」导出来，
  再写回默认值。
- Swift 6 严格并发：界面和 `Store` 都在主线程（`@MainActor`）；`core/` 里都是值类型，标 `Sendable`。
- 注释、界面文字都用中文，跟周围的写法一致。
- 界面有简体中文、English 两种，设置里选，马上生效；没选过跟着手机（开发语言是英文，其他系统语言显示英文）。
  界面文字一律写 `tr("中文原文", 参数...)`（`Language.swift`）：中文原文就是 `Localizable.xcstrings` 的键，
  要填值的地方在键里写 `%@`，不能用插值。不要写 `Text("中文")`，那样不跟设置里的语言走。
  加新文字时在 catalog 里补上每种语言，跑 `python3 app/check_strings.py`（CI 也跑）。
  为了不用处理英文单复数，数字单独显示，说明文字里不带数字（「今天忍住的次数」加一个大数字）。
- 存档（`Journal`）是直接编成 JSON 存的：加字段要用可选类型或者自己写解码，不然旧存档读不出来。
  读不懂的存档 `Store` 会改名留着，不覆盖。
- 震动都走 `Haptics.swift`，别在界面里直接调系统的震动。
- 不放广告。竞品的差评几乎全是广告和一上来就收费。
