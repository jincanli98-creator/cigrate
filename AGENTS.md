# NotACig / 空燃（iOS 戒烟 App）

用模拟抽烟代替真烟：想抽的时候打开 App，用打火机点一根虚拟的烟，抽完记一次「忍住了」。
要靠动效和手感（烟雾、火苗、震动）做得比同类好，再加打卡。目标是上架 App Store，定位是戒烟。

纯 SwiftUI + Swift 6，只用系统框架，不加第三方依赖，iOS 17+，只做 iPhone 竖屏、只有深色。
数据只存在手机上，没有服务器。开发流程沿用「一滑长图」（`E:\截长图\changtu`）那一套。

名字：英文 NotACig，中文「空燃」（`Info.plist` 和 `InfoPlist.xcstrings` 里的 `CFBundleDisplayName`）。
`Cigrate` 是早先暂定的名字，仓库、文件夹、工程和代码里还叫这个（`Cigrate/`、`CigrateCore`），用户看不到，不用改。
没用 Unlit：App Store 上已经有好几个戒烟 App 叫这个。

## 第一版做什么

- 一个打火机加一根烟，走完整流程：点火、吸、弹灰、掐灭。
- 「忍住一根」打卡、没抽真烟的天数、少抽了几根、省了多少钱。抽了真烟只记一笔，别的记录不清零。
  省下的钱照设置里的「以前一天抽几根」算：本来会抽的烟减去记下的真烟，跟点了多少根虚拟烟没关系
  （早先是忍住一次算一根，一天点三十根虚拟烟，省的钱比原来抽的还多）。
- 记录页：顶上一个烧着的环，中间是没抽真烟的天数，烧到哪是离下一个目标（1、3、7、14、30……天）还有多远；
  下面是省的钱、少抽的烟、忍住的次数；最近五周一天一格（忍住越多越亮，抽了真烟的那天套红圈）；
  抽完以后三种回答各占多少；一个 24 小时的钟面，是每次点虚拟烟在几点，攒够 10 次才说哪个钟点最容易想抽。
- 爆珠：按一下滤嘴捏破，震一下，之后的烟带薄荷色；不捏就是普通的烟。配方里的 `capsule` 是开关。
- 能选款式：没点着的时候点右上角，选烟（普通、细支、粗支、雪茄）、要不要爆珠、打火机的外壳（八种）。
  选了马上换，下次打开还是这一套。现在都是免费的。
- 烟可以拖着挪地方（按住就拖；抽着的时候按住不动是吸气），位置记着。
- 每个动作有声音（先用合成的）和震动（Core Haptics），吸气的时候气流声和震动一直有、越吸越重。
  设置里各有一个开关。声音跟着手机的静音开关走（静音时不响），不打断正在放的音乐。
- 每次抽完问一句「现在还想抽吗」。回答攒下来，用来看模拟抽烟到底有没有用。

放到第二版：锁屏小组件、手表、更多款式加内购（StoreKit 2 一次性买断，不放广告）、火柴、
「此刻多少人也在忍」（要后端）。

以后还想加的动作（都只能在真机上试）：点火的时候闪一下（屏幕，或者背面的闪光灯）；
甩两下手机开盖并点着，模仿翻盖打火机。甩手机要按当时的状态分：没点着是开盖点火，抽的时候是弹灰。

## 还没定的

- **商标没查过**。App 已经在 App Store Connect 建好了（名称 NotACig，bundle ID `com.notacig.app`，
  对应 `app/gen_project.py` 里的 `BUNDLE_ID`，**不能再改**）。第一个 TestFlight 版本 0.1 (2) 是 2026-12-12 传的。
- **图标**：`Assets.xcassets/AppIcon.appiconset/icon.png` 是占位的。
- **声音**：现在是照原型合成的（`SoundSynth`），正式版要换成录音（开盖、合盖、搓火轮、点着、吸、吐、弹灰，
  还有捏破爆珠的那一声）。合成的这一版和新的震动（2026-12-13 写的）**还没在真机上听过、试过**：
  打着火、弹烟灰这几声偏低，手机的小喇叭不一定出得来；各种声音放大的倍数（`Sounds` 里的 boost）是估的。
- **用户第一次在真机上试（2026-12-12，版本 0.1 (2)）的反馈**：整体「太 Demo」。具体是没有声音、震动太弱、
  烟和打火机看着假、记录页不好看。烟雾最浓的时候也流畅，帧率不用担心了
  （万一别的机型不流畅，只用换烟雾那一层的画法：`RitualView` 里单独的一张画布，按一半分辨率画的 SwiftUI Canvas）。
  记录页 2026-12-13 重做了一版（当时云端额度用完，**还没看过截图**）。还没做的：火柴、烟和打火机画得更真。

## 目录

- `prototype/`：浏览器动效原型（Canvas 2D 加粒子，不用着色器）。手感先在这里调，再照着写 Swift。
  运行：`python -m http.server 8765 --bind 127.0.0.1 --directory prototype`，打开 http://127.0.0.1:8765 。
- `core/`：Swift 包 `CigrateCore`，只有数值和记录的逻辑，不碰界面：
  `Tuning`（一款烟的配方：尺寸、外观和手感参数）、`Catalog`（能选的几种烟和打火机外壳）、
  `Cigarette`（一根烟烧到哪了）、`Lighter`（打火机）、
  `Smoke`（烟雾和碎屑的粒子）、`SoundSynth`（合成各种声音的采样）、
  `RitualScene`（「抽一根」整个画面的状态：每帧算一步，手指按在哪也归它分）、
  `Noise`（原型里的噪声函数）、`Journal`（记录和统计）。有测试。
  源码直接编进 App，不走 SPM。
- `app/`：App 本体（`Cigrate/`）。`Store` 管存盘，`RitualView` 抽一根（画法在 `ScenePainter`，贴图在 `SceneTextures`，
  选款的面板是 `LoadoutPanel`），`Sounds` 放声音，`Haptics` 震动，
  `StatsView` 记录，`SettingsView` 设置，`TuningView` 调参面板（只有测试版有）。

## 编译

没有 Mac：只在 GitHub Actions（`runs-on: xcode-27`）上编译。

- `core-test.yml`：跑 `core/` 的测试。
- `app-build.yml`：检查文字、检查工程文件是不是最新的，然后不签名编译。
- `app-preview.yml`：**只手动触发**（`gh workflow run app-preview.yml`，改了画面要看效果的时候再跑）。
  在云端模拟器里把每个画面截成图；再让「抽一根」自己演示一遍（用打火机点着、吸、吐烟圈、
  弹灰，演示的脚本在 `RitualView.demo`），隔一秒截一张，图在附件 `app-preview` 里；再录开头十几秒的视频，
  单独放在 `app-preview-video`（视频很大，一秒一两兆，别录长）。看界面先看这个。
  新加画面时在 `AppInfo.swift` 的 `PreviewScreen` 里加一项，流程文件的循环里也加上。
  各种款式也各截一张（`style-烟-外壳`）：哪种烟、哪个外壳是当启动参数传的（`-cigaretteKind cigar -lighterSkin brass`）。
- `app-testflight.yml`：手动触发，签名后传 TestFlight，build 号 = run 号。别和「一滑长图」的上传同时跑。
  仓库密钥 `ASC_KEY_P8` 是从网页粘贴的，格式容易走样（第一次就漏了开头结尾两行），
  所以先由 `.github/scripts/write_api_key.py` 整理成标准的 .p8 再给 Xcode。
- `app-testflight-status.yml`：手动触发，查传上去的版本苹果处理到哪了（处理完才能在手机的 TestFlight 里装）。
  只读，在 Linux 上跑，结果在日志里。

每个流程都设了 `timeout-minutes`：云端的模拟器偶尔会卡住不动（平时十来分钟的预览卡过四十多分钟），
不设的话会空跑到 6 小时。新加流程也要设。

**仓库现在是公开的**（2026-12-13 用户决定的，为了云端编译不花钱：公开仓库用标准的云端机器免费。
改完以后重跑的编译和测试都能启动、都通过；用量是不是真的不再涨，要用户在 GitHub 的 Billing 里看，这边读不到）。
打算等手感做到像样、有了值得保护的东西再转回私有，到时候付费或者买 Mac。
公开期间推上去的东西谁都能看，转回私有也收不回别人已经拿走的那份，所以：密钥、证书、Team ID、Key ID、
Issuer ID 只放仓库密钥里，不写进文件，也不在流程里打印出来；运行日志和附件（截图、视频）同样是公开的。
不要加 LICENSE 文件（没有它，别人在法律上无权用这些代码）。

**转回私有以后，云端的分钟要省着用**：私有仓库用云端的 Mac 一分钟 0.062 美元，免费额度一个月 12 美元，
也就是 190 多分钟（和「一滑长图」共用一个账号）。
预览一次十几分钟，一次就是六块钱左右：2026-12-12 这个仓库一天跑了 13 次预览，占了全部用量的近九成，当天额度就用完了。
额度用完时任务一启动就失败、一步都不跑，报的是 `The job was not started because recent account payments
have failed or your spending limit needs to be increased`：这不是代码的问题，要用户去 GitHub 的 Billing 里处理。
所以：几处改动攒在一起推；预览只在要看画面的时候手动跑；只改说明的提交带 `[skip ci]`。

`project.pbxproj` 由 `app/gen_project.py` 生成（文件列表、版本号、bundle ID、最低系统都在脚本里）。
加删 Swift 文件后运行 `python3 app/gen_project.py` 重新生成，别手改。

震动、对麦克风吹气、甩手机在模拟器里没有，只能传 TestFlight 在真机上试。

## 写代码

- **原型和 Swift 一一对应**：`Tuning` 的参数名、单位、默认值跟 `prototype/proto.js` 里的 `P` 一样；
  `RitualScene`、`Smoke`、`Cigarette` 的算法跟原型的 `update` 和各个动作一样；`ScenePainter` 的画法、颜色
  跟原型「画」那一节一样。改一边要改另一边。长度的单位是原型画面里的像素（原型画面宽 390，等于 iPhone 上的点）。
  原型的画面是 390 × 844、按钮在最底下；手机高矮不一、按钮在标签栏上面，所以 Swift 里的位置都按
  `Stage`（屏幕多高、按钮的下沿在哪）来算，默认值就是原型的画面。
  有两处做法跟原型不一样、看起来一样（原因写在 `SceneTextures` 里）：火星和火苗附近的烟带暖光，原型是画完以后
  整块染一遍，Swift 是每个烟点按远近掺一份暖色的贴图；细烟的贴图 Swift 做了大小几份，画多大挑多大的。
  爆珠是先在 Swift 这边做的，**原型里还没有**（`Tuning.capsule`、`RitualScene.popCapsule`、震动点位 `capsule`、
  `ScenePainter.drawCapsulePop`、薄荷色的烟雾贴图）：原型补上以前，这一块以 Swift 为准。
  款式（`Catalog`、`Tuning.look`、`Tuning.lighterLook`）和拖着烟挪地方（`RitualScene.place`）也是，原型里只有一款、位置固定。
- **一款烟、一个打火机是一份数据**：款式之间的差别（外观、烧得快慢、烟雾、声音）都放进数值里，
  `Tuning` 就是一款的配方；不要在画面代码里按款式的名字写分支（画法只看配方里的外观：滤嘴是哪种、是不是茄衣、
  有没有标环、外壳什么颜色什么花纹）。
  能选的几种在 `Catalog.swift`：`CigaretteKind.apply` 是在调参面板那份数值上改几处（尺寸直接换，手感乘倍数，
  所以调参面板里调过的手感每一种都跟着变）；`LighterSkin.look` 是外壳的颜色和花纹；
  `Loadout`（选的这一套）`.recipe(from:)` 出来的就是「抽一根」用的配方（`Store.recipe`）。加一款就在这里加一项。
  尺寸（`tobaccoLength`、`filterLength`、`cigaretteWidth`）和外观在配方里；打火机的尺寸还写在 `Lighter` 里。
- 开着旁白（VoiceOver）没法拖打火机，这时候底下换成一个「点火」按钮直接点着。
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
- 震动都走 `Haptics.swift`，声音都走 `Sounds.swift`，别在界面里直接调系统的。什么时候震、什么时候响由
  `RitualScene` 的 `Event` 定（跟原型的震动点位同名），两个文件只管每一种怎么震、怎么响。
  声音的样子在 `SoundSynth` 里，数字跟原型的 `SFX` 一样；原型是在电脑上调的，照那个响度手机上几乎听不见，
  所以 `Sounds` 放的时候每一种乘一个倍数（boost）：嫌哪一种轻了重了改那里，不要改 `SoundSynth`。
  这两个文件里系统在别的线程上叫的回调（Core Haptics 的 stoppedHandler、resetHandler）要写成 `@Sendable`，
  里面再 `Task { @MainActor in … }` 回主线程：不这样写的话闭包会被当成主线程的，系统一叫就崩。
- 不放广告。竞品的差评几乎全是广告和一上来就收费。
