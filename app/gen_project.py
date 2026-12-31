"""生成 app/Cigrate.xcodeproj（手写格式，跟「一滑长图」的一样）。加删文件、改版本号、改 bundle ID 都改这里，然后运行：
python3 app/gen_project.py
不要手改 project.pbxproj。云端编译（app-build.yml）会检查生成的结果和仓库里的是不是一样。
"""
import os

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
proj_dir = os.path.join(root, "app", "Cigrate.xcodeproj")

# 版本号。build 号由云端打包时填（等于 GitHub 的 run 号）。
VERSION = "1.0"
# 名字和 bundle ID 还是暂定的。bundle ID 在 App Store Connect 建好 App 以后就不能改了，建之前定下来。
BUNDLE_ID = "com.notacig.app"
# 最低支持的系统。用到的都是 iOS 17 就有的东西（@Observable、Canvas、TimelineView）。
DEPLOYMENT_TARGET = "17.0"
# 界面语言。要加语言见 Cigrate/Language.swift 开头的说明。
LANGUAGES = ["en", "zh-Hans"]

APP_FILES = ["CigrateApp.swift", "AppInfo.swift", "Language.swift", "Names.swift", "Theme.swift", "Haptics.swift", "Sounds.swift",
             "Flashlight.swift", "Motion.swift", "Store.swift", "Shop.swift", "Photos.swift", "Money.swift",
             "RootView.swift", "WelcomeView.swift", "RitualView.swift", "Guide.swift", "StageStyle.swift", "StageControls.swift",
             "TripSheet.swift", "LoadoutPanel.swift", "OwnEditor.swift", "Thumbs.swift",
             "CloseModel.swift", "CloseView.swift", "CloseGPU.swift", "CloseArt.swift", "CloseRenderer.swift",
             "CloseShaders.swift", "CloseShaders.metal",
             "CityPicture.swift", "SkylineView.swift", "SmokeNoteView.swift", "PackTiles.swift", "LogStyleView.swift",
             "WidgetFace.swift", "WidgetGallery.swift",
             "PageStyle.swift", "StatsView.swift", "SettingsView.swift", "FullSetView.swift", "PrivacyView.swift", "SourcesView.swift", "ReadingsView.swift", "OddityPickerView.swift"]
# 桌面和锁屏的小组件（CigrateWidget/，一个扩展）。它自己的文件只有这一个，
# 另外把 SHARED_FILES 里那几个 App 的文件、core/ 的全部、两份文字也编进去。
WIDGET_FILES = ["CigrateWidget.swift"]
# 同时编进 App 和小组件的文件：小组件长什么样、那片城市怎么画、颜色
SHARED_FILES = ["WidgetFace.swift", "CityPicture.swift", "Theme.swift", "Money.swift"]
assert set(SHARED_FILES) <= set(APP_FILES)
# 数值和记录的逻辑（core/，Swift 包）：源码直接编进 App，不走 SPM
CORE_FILES = ["Catalog.swift", "Lighters.swift", "Kit.swift", "CloseMath.swift", "Noise.swift", "AirGrid.swift", "WispSheet.swift",
              "MouthSmoke.swift", "WetGlass.swift", "Storm.swift", "Town.swift", "MyWindows.swift", "Outside.swift",
              "CloseScene.swift", "CloseScene+Picture.swift", "Lesson.swift", "Breeze.swift", "SoundSynth.swift",
              "Sighting.swift", "Oddity.swift", "Christmas.swift", "Journal.swift", "PackLedger.swift", "Journey.swift", "Recovery.swift",
              "Backup.swift", "WidgetDigest.swift", "FullSet.swift"]
# 窗外那座城的几张底图（怎么来的见 prototype/close/city.html）：记录页和小组件上都有它。App 里一份大的（app/），
# 小组件自己一份小的（app/CigrateWidget/，gen_widget_city.py 缩出来的）：小组件只给 30 MB 内存。
CITY = "City.xcassets"
# 界面文字和 Info.plist 里给用户看的文字
CATALOGS = ["Localizable.xcstrings", "InfoPlist.xcstrings"]
# 隐私清单：申报 App 用了哪几类苹果要求说明理由的系统接口（现在只有存设置的 UserDefaults），没有它提交审核会被挡。
# 只有 App 有：小组件扩展不用 UserDefaults（它读的是钥匙串）。扩展要是以后用了，得另给它一份。
PRIVACY = "PrivacyInfo.xcprivacy"

counter = [0]


def new_id():
    counter[0] += 1
    return f"C1{counter[0]:022X}"


ids = {}
for key in ["project", "app_target", "widget_target", "proxy", "dependency",
            "app_sources", "app_frameworks", "app_resources", "app_embed",
            "widget_sources", "widget_frameworks", "widget_resources",
            "group_main", "group_products", "group_app", "group_widget", "group_core",
            "list_project", "list_app", "list_widget",
            "cfg_project_debug", "cfg_project_release", "cfg_app_debug", "cfg_app_release",
            "cfg_widget_debug", "cfg_widget_release",
            "ref_app_product", "ref_widget_product", "ref_assets", "ref_app_plist", "ref_widget_plist",
            "ref_app_entitlements", "ref_widget_entitlements", "build_assets", "build_embed",
            "ref_privacy", "build_privacy", "ref_city", "build_city", "widget_build_city"]:
    ids[key] = new_id()
ref = {name: new_id() for name in APP_FILES + WIDGET_FILES + CORE_FILES}
build = {name: new_id() for name in APP_FILES + CORE_FILES}
widget_build = {name: new_id() for name in WIDGET_FILES + SHARED_FILES + CORE_FILES}
catalog_ref = {name: new_id() for name in CATALOGS}
catalog_build = {name: new_id() for name in CATALOGS}
widget_catalog_build = {name: new_id() for name in CATALOGS}
ids["ref_widget_city"] = new_id()

L = []
w = L.append
w("// !$*UTF8*$!")
w("{")
w("\tarchiveVersion = 1;")
w("\tclasses = {\n\t};")
w("\tobjectVersion = 56;")
w("\tobjects = {")
w("")
w("/* Begin PBXBuildFile section */")
for name in APP_FILES + CORE_FILES:
    w(f"\t\t{build[name]} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref[name]} /* {name} */; }};")
w(f"\t\t{ids['build_assets']} /* Assets.xcassets in Resources */ = {{isa = PBXBuildFile; fileRef = {ids['ref_assets']} /* Assets.xcassets */; }};")
for name in CATALOGS:
    w(f"\t\t{catalog_build[name]} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {catalog_ref[name]} /* {name} */; }};")
w(f"\t\t{ids['build_privacy']} /* {PRIVACY} in Resources */ = {{isa = PBXBuildFile; fileRef = {ids['ref_privacy']} /* {PRIVACY} */; }};")
for key, source in [("build_city", "ref_city"), ("widget_build_city", "ref_widget_city")]:
    w(f"\t\t{ids[key]} /* {CITY} in Resources */ = {{isa = PBXBuildFile; fileRef = {ids[source]} /* {CITY} */; }};")
for name in WIDGET_FILES + SHARED_FILES + CORE_FILES:
    w(f"\t\t{widget_build[name]} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref[name]} /* {name} */; }};")
for name in CATALOGS:
    w(f"\t\t{widget_catalog_build[name]} /* {name} in Resources */ = {{isa = PBXBuildFile; fileRef = {catalog_ref[name]} /* {name} */; }};")
w(f"\t\t{ids['build_embed']} /* CigrateWidget.appex in Embed Foundation Extensions */ = {{isa = PBXBuildFile; fileRef = {ids['ref_widget_product']} /* CigrateWidget.appex */; settings = {{ATTRIBUTES = (RemoveHeadersOnCopy, ); }}; }};")
w("/* End PBXBuildFile section */")
w("")
# App 编之前先编小组件，再把它装进 App 里（PlugIns/）
w("/* Begin PBXContainerItemProxy section */")
w(f"\t\t{ids['proxy']} /* PBXContainerItemProxy */ = {{")
w("\t\t\tisa = PBXContainerItemProxy;")
w(f"\t\t\tcontainerPortal = {ids['project']} /* Project object */;")
w("\t\t\tproxyType = 1;")
w(f"\t\t\tremoteGlobalIDString = {ids['widget_target']};")
w("\t\t\tremoteInfo = CigrateWidget;")
w("\t\t};")
w("/* End PBXContainerItemProxy section */")
w("")
w("/* Begin PBXCopyFilesBuildPhase section */")
w(f"\t\t{ids['app_embed']} /* Embed Foundation Extensions */ = {{")
w("\t\t\tisa = PBXCopyFilesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w('\t\t\tdstPath = "";')
w("\t\t\tdstSubfolderSpec = 13;")
w("\t\t\tfiles = (")
w(f"\t\t\t\t{ids['build_embed']} /* CigrateWidget.appex in Embed Foundation Extensions */,")
w("\t\t\t);")
w('\t\t\tname = "Embed Foundation Extensions";')
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w("/* End PBXCopyFilesBuildPhase section */")
w("")
w("/* Begin PBXFileReference section */")
for name in APP_FILES + WIDGET_FILES + CORE_FILES:
    kind = "sourcecode.metal" if name.endswith(".metal") else "sourcecode.swift"
    # 名字里带加号的要加引号
    path = f'"{name}"' if "+" in name else name
    w(f'\t\t{ref[name]} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = {kind}; path = {path}; sourceTree = "<group>"; }};')
for key in ["ref_city", "ref_widget_city"]:
    w(f'\t\t{ids[key]} /* {CITY} */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = {CITY}; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_assets"]} /* Assets.xcassets */ = {{isa = PBXFileReference; lastKnownFileType = folder.assetcatalog; path = Assets.xcassets; sourceTree = "<group>"; }};')
for name in CATALOGS:
    w(f'\t\t{catalog_ref[name]} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = text.json.xcstrings; path = {name}; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_privacy"]} /* {PRIVACY} */ = {{isa = PBXFileReference; lastKnownFileType = text.xml; path = {PRIVACY}; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_app_plist"]} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_widget_plist"]} /* Info.plist */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = Info.plist; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_app_entitlements"]} /* Cigrate.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = Cigrate.entitlements; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_widget_entitlements"]} /* CigrateWidget.entitlements */ = {{isa = PBXFileReference; lastKnownFileType = text.plist.entitlements; path = CigrateWidget.entitlements; sourceTree = "<group>"; }};')
w(f'\t\t{ids["ref_app_product"]} /* Cigrate.app */ = {{isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = Cigrate.app; sourceTree = BUILT_PRODUCTS_DIR; }};')
w(f'\t\t{ids["ref_widget_product"]} /* CigrateWidget.appex */ = {{isa = PBXFileReference; explicitFileType = "wrapper.app-extension"; includeInIndex = 0; path = CigrateWidget.appex; sourceTree = BUILT_PRODUCTS_DIR; }};')
w("/* End PBXFileReference section */")
w("")
w("/* Begin PBXFrameworksBuildPhase section */")
for key in ["app_frameworks", "widget_frameworks"]:
    w(f"\t\t{ids[key]} /* Frameworks */ = {{")
    w("\t\t\tisa = PBXFrameworksBuildPhase;")
    w("\t\t\tbuildActionMask = 2147483647;")
    w("\t\t\tfiles = (\n\t\t\t);")
    w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
    w("\t\t};")
w("/* End PBXFrameworksBuildPhase section */")
w("")
w("/* Begin PBXGroup section */")
w(f"\t\t{ids['group_main']} = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
w(f"\t\t\t\t{ids['group_app']} /* Cigrate */,")
w(f"\t\t\t\t{ids['group_widget']} /* CigrateWidget */,")
w(f"\t\t\t\t{ids['group_core']} /* CigrateCore */,")
w(f"\t\t\t\t{ids['ref_city']} /* {CITY} */,")
w(f"\t\t\t\t{ids['group_products']} /* Products */,")
w("\t\t\t);")
w('\t\t\tsourceTree = "<group>";')
w("\t\t};")
w(f"\t\t{ids['group_products']} /* Products */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
w(f"\t\t\t\t{ids['ref_app_product']} /* Cigrate.app */,")
w(f"\t\t\t\t{ids['ref_widget_product']} /* CigrateWidget.appex */,")
w("\t\t\t);")
w("\t\t\tname = Products;")
w('\t\t\tsourceTree = "<group>";')
w("\t\t};")
w(f"\t\t{ids['group_app']} /* Cigrate */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
for name in APP_FILES:
    w(f"\t\t\t\t{ref[name]} /* {name} */,")
w(f"\t\t\t\t{ids['ref_assets']} /* Assets.xcassets */,")
for name in CATALOGS:
    w(f"\t\t\t\t{catalog_ref[name]} /* {name} */,")
w(f"\t\t\t\t{ids['ref_privacy']} /* {PRIVACY} */,")
w(f"\t\t\t\t{ids['ref_app_plist']} /* Info.plist */,")
w(f"\t\t\t\t{ids['ref_app_entitlements']} /* Cigrate.entitlements */,")
w("\t\t\t);")
w("\t\t\tpath = Cigrate;")
w('\t\t\tsourceTree = "<group>";')
w("\t\t};")
w(f"\t\t{ids['group_widget']} /* CigrateWidget */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
for name in WIDGET_FILES:
    w(f"\t\t\t\t{ref[name]} /* {name} */,")
w(f"\t\t\t\t{ids['ref_widget_city']} /* {CITY} */,")
w(f"\t\t\t\t{ids['ref_widget_plist']} /* Info.plist */,")
w(f"\t\t\t\t{ids['ref_widget_entitlements']} /* CigrateWidget.entitlements */,")
w("\t\t\t);")
w("\t\t\tpath = CigrateWidget;")
w('\t\t\tsourceTree = "<group>";')
w("\t\t};")
w(f"\t\t{ids['group_core']} /* CigrateCore */ = {{")
w("\t\t\tisa = PBXGroup;")
w("\t\t\tchildren = (")
for name in CORE_FILES:
    w(f"\t\t\t\t{ref[name]} /* {name} */,")
w("\t\t\t);")
w("\t\t\tname = CigrateCore;")
w("\t\t\tpath = ../core/Sources/CigrateCore;")
w('\t\t\tsourceTree = "<group>";')
w("\t\t};")
w("/* End PBXGroup section */")
w("")
w("/* Begin PBXNativeTarget section */")
w(f"\t\t{ids['app_target']} /* Cigrate */ = {{")
w("\t\t\tisa = PBXNativeTarget;")
w(f'\t\t\tbuildConfigurationList = {ids["list_app"]} /* Build configuration list for PBXNativeTarget "Cigrate" */;')
w("\t\t\tbuildPhases = (")
w(f"\t\t\t\t{ids['app_sources']} /* Sources */,")
w(f"\t\t\t\t{ids['app_frameworks']} /* Frameworks */,")
w(f"\t\t\t\t{ids['app_resources']} /* Resources */,")
w(f"\t\t\t\t{ids['app_embed']} /* Embed Foundation Extensions */,")
w("\t\t\t);")
w("\t\t\tbuildRules = (\n\t\t\t);")
w("\t\t\tdependencies = (")
w(f"\t\t\t\t{ids['dependency']} /* PBXTargetDependency */,")
w("\t\t\t);")
w("\t\t\tname = Cigrate;")
w("\t\t\tproductName = Cigrate;")
w(f"\t\t\tproductReference = {ids['ref_app_product']} /* Cigrate.app */;")
w('\t\t\tproductType = "com.apple.product-type.application";')
w("\t\t};")
w(f"\t\t{ids['widget_target']} /* CigrateWidget */ = {{")
w("\t\t\tisa = PBXNativeTarget;")
w(f'\t\t\tbuildConfigurationList = {ids["list_widget"]} /* Build configuration list for PBXNativeTarget "CigrateWidget" */;')
w("\t\t\tbuildPhases = (")
w(f"\t\t\t\t{ids['widget_sources']} /* Sources */,")
w(f"\t\t\t\t{ids['widget_frameworks']} /* Frameworks */,")
w(f"\t\t\t\t{ids['widget_resources']} /* Resources */,")
w("\t\t\t);")
w("\t\t\tbuildRules = (\n\t\t\t);")
w("\t\t\tdependencies = (\n\t\t\t);")
w("\t\t\tname = CigrateWidget;")
w("\t\t\tproductName = CigrateWidget;")
w(f"\t\t\tproductReference = {ids['ref_widget_product']} /* CigrateWidget.appex */;")
w('\t\t\tproductType = "com.apple.product-type.app-extension";')
w("\t\t};")
w("/* End PBXNativeTarget section */")
w("")
w("/* Begin PBXProject section */")
w(f"\t\t{ids['project']} /* Project object */ = {{")
w("\t\t\tisa = PBXProject;")
w("\t\t\tattributes = {")
w("\t\t\t\tBuildIndependentTargetsInParallel = 1;")
w("\t\t\t\tLastSwiftUpdateCheck = 1600;")
w("\t\t\t\tLastUpgradeCheck = 1600;")
w("\t\t\t\tTargetAttributes = {")
for key in ["app_target", "widget_target"]:
    w(f"\t\t\t\t\t{ids[key]} = {{")
    w("\t\t\t\t\t\tCreatedOnToolsVersion = 16.0;")
    w("\t\t\t\t\t};")
w("\t\t\t\t};")
w("\t\t\t};")
w(f'\t\t\tbuildConfigurationList = {ids["list_project"]} /* Build configuration list for PBXProject "Cigrate" */;')
w('\t\t\tcompatibilityVersion = "Xcode 14.0";')
# 开发语言是英文：系统语言不在 LANGUAGES 里时，界面显示英文
w("\t\t\tdevelopmentRegion = en;")
w("\t\t\thasScannedForEncodings = 0;")
w("\t\t\tknownRegions = (")
for language in LANGUAGES:
    w(f'\t\t\t\t"{language}",' if "-" in language else f"\t\t\t\t{language},")
w("\t\t\t\tBase,")
w("\t\t\t);")
w(f"\t\t\tmainGroup = {ids['group_main']};")
w(f"\t\t\tproductRefGroup = {ids['group_products']} /* Products */;")
w('\t\t\tprojectDirPath = "";')
w('\t\t\tprojectRoot = "";')
w("\t\t\ttargets = (")
w(f"\t\t\t\t{ids['app_target']} /* Cigrate */,")
w(f"\t\t\t\t{ids['widget_target']} /* CigrateWidget */,")
w("\t\t\t);")
w("\t\t};")
w("/* End PBXProject section */")
w("")
w("/* Begin PBXResourcesBuildPhase section */")
w(f"\t\t{ids['app_resources']} /* Resources */ = {{")
w("\t\t\tisa = PBXResourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
w(f"\t\t\t\t{ids['build_assets']} /* Assets.xcassets in Resources */,")
w(f"\t\t\t\t{ids['build_city']} /* {CITY} in Resources */,")
for name in CATALOGS:
    w(f"\t\t\t\t{catalog_build[name]} /* {name} in Resources */,")
w(f"\t\t\t\t{ids['build_privacy']} /* {PRIVACY} in Resources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w(f"\t\t{ids['widget_resources']} /* Resources */ = {{")
w("\t\t\tisa = PBXResourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
w(f"\t\t\t\t{ids['widget_build_city']} /* {CITY} in Resources */,")
for name in CATALOGS:
    w(f"\t\t\t\t{widget_catalog_build[name]} /* {name} in Resources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w("/* End PBXResourcesBuildPhase section */")
w("")
w("/* Begin PBXSourcesBuildPhase section */")
w(f"\t\t{ids['app_sources']} /* Sources */ = {{")
w("\t\t\tisa = PBXSourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
for name in APP_FILES + CORE_FILES:
    w(f"\t\t\t\t{build[name]} /* {name} in Sources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w(f"\t\t{ids['widget_sources']} /* Sources */ = {{")
w("\t\t\tisa = PBXSourcesBuildPhase;")
w("\t\t\tbuildActionMask = 2147483647;")
w("\t\t\tfiles = (")
for name in WIDGET_FILES + SHARED_FILES + CORE_FILES:
    w(f"\t\t\t\t{widget_build[name]} /* {name} in Sources */,")
w("\t\t\t);")
w("\t\t\trunOnlyForDeploymentPostprocessing = 0;")
w("\t\t};")
w("/* End PBXSourcesBuildPhase section */")
w("")
w("/* Begin PBXTargetDependency section */")
w(f"\t\t{ids['dependency']} /* PBXTargetDependency */ = {{")
w("\t\t\tisa = PBXTargetDependency;")
w(f"\t\t\ttarget = {ids['widget_target']} /* CigrateWidget */;")
w(f"\t\t\ttargetProxy = {ids['proxy']} /* PBXContainerItemProxy */;")
w("\t\t};")
w("/* End PBXTargetDependency section */")
w("")


def settings_block(cfg_id, name, settings):
    w(f"\t\t{cfg_id} /* {name} */ = {{")
    w("\t\t\tisa = XCBuildConfiguration;")
    w("\t\t\tbuildSettings = {")
    for k, v in settings:
        if isinstance(v, list):
            w(f"\t\t\t\t{k} = (")
            for item in v:
                w(f"\t\t\t\t\t{item},")
            w("\t\t\t\t);")
        else:
            w(f"\t\t\t\t{k} = {v};")
    w("\t\t\t};")
    w(f"\t\t\tname = {name};")
    w("\t\t};")


project_common = [
    ("ALWAYS_SEARCH_USER_PATHS", "NO"),
    ("CLANG_ENABLE_MODULES", "YES"),
    ("CLANG_ENABLE_OBJC_ARC", "YES"),
    ("CLANG_WARN_UNGUARDED_AVAILABILITY", "YES_AGGRESSIVE"),
    ("COPY_PHASE_STRIP", "NO"),
]
w("/* Begin XCBuildConfiguration section */")
settings_block(ids["cfg_project_debug"], "Debug", project_common + [
    ("DEBUG_INFORMATION_FORMAT", "dwarf"),
    ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
    ("ENABLE_TESTABILITY", "YES"),
    ("GCC_OPTIMIZATION_LEVEL", "0"),
    ("GCC_PREPROCESSOR_DEFINITIONS", ['"DEBUG=1"', '"$(inherited)"']),
    ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
    ("ONLY_ACTIVE_ARCH", "YES"),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_ACTIVE_COMPILATION_CONDITIONS", "DEBUG"),
    ("SWIFT_OPTIMIZATION_LEVEL", '"-Onone"'),
])
settings_block(ids["cfg_project_release"], "Release", project_common + [
    ("DEBUG_INFORMATION_FORMAT", '"dwarf-with-dsym"'),
    ("ENABLE_NS_ASSERTIONS", "NO"),
    ("ENABLE_STRICT_OBJC_MSGSEND", "YES"),
    ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
    ("SDKROOT", "iphoneos"),
    ("SWIFT_COMPILATION_MODE", "wholemodule"),
    ("SWIFT_OPTIMIZATION_LEVEL", '"-O"'),
    ("VALIDATE_PRODUCT", "YES"),
])
app_settings = [
    ("ASSETCATALOG_COMPILER_APPICON_NAME", "AppIcon"),
    # App 和小组件共用钥匙串里的一个组：App 把记录的摘要放进去，小组件从里面读（见 WidgetFace.swift 的 WidgetShare）
    ("CODE_SIGN_ENTITLEMENTS", "Cigrate/Cigrate.entitlements"),
    ("CODE_SIGN_STYLE", "Automatic"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("DEAD_CODE_STRIPPING", "YES"),
    ("DEVELOPMENT_TEAM", '""'),
    ("GENERATE_INFOPLIST_FILE", "NO"),
    ("INFOPLIST_FILE", "Cigrate/Info.plist"),
    ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
    ("LD_RUNPATH_SEARCH_PATHS", ['"$(inherited)"', '"@executable_path/Frameworks"']),
    ("MARKETING_VERSION", VERSION),
    ("PRODUCT_BUNDLE_IDENTIFIER", BUNDLE_ID),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SDKROOT", "iphoneos"),
    # 模拟器也要能编：云端截图（app-preview.yml）是装进模拟器跑的
    ("SUPPORTED_PLATFORMS", '"iphoneos iphonesimulator"'),
    ("SWIFT_EMIT_LOC_STRINGS", "NO"),
    ("SWIFT_VERSION", "6.0"),
    ("TARGETED_DEVICE_FAMILY", "1"),
]
settings_block(ids["cfg_app_debug"], "Debug", app_settings)
settings_block(ids["cfg_app_release"], "Release", app_settings)
widget_settings = [
    ("APPLICATION_EXTENSION_API_ONLY", "YES"),
    ("CODE_SIGN_ENTITLEMENTS", "CigrateWidget/CigrateWidget.entitlements"),
    ("CODE_SIGN_STYLE", "Automatic"),
    ("CURRENT_PROJECT_VERSION", "1"),
    ("DEAD_CODE_STRIPPING", "YES"),
    ("DEVELOPMENT_TEAM", '""'),
    ("GENERATE_INFOPLIST_FILE", "NO"),
    ("INFOPLIST_FILE", "CigrateWidget/Info.plist"),
    ("IPHONEOS_DEPLOYMENT_TARGET", DEPLOYMENT_TARGET),
    ("LD_RUNPATH_SEARCH_PATHS", ['"$(inherited)"', '"@executable_path/Frameworks"',
                                '"@executable_path/../../Frameworks"']),
    ("MARKETING_VERSION", VERSION),
    # 扩展的 bundle ID 必须以 App 的开头
    ("PRODUCT_BUNDLE_IDENTIFIER", BUNDLE_ID + ".widget"),
    ("PRODUCT_NAME", '"$(TARGET_NAME)"'),
    ("SDKROOT", "iphoneos"),
    ("SKIP_INSTALL", "YES"),
    ("SUPPORTED_PLATFORMS", '"iphoneos iphonesimulator"'),
    ("SWIFT_EMIT_LOC_STRINGS", "NO"),
    ("SWIFT_VERSION", "6.0"),
    ("TARGETED_DEVICE_FAMILY", "1"),
]
settings_block(ids["cfg_widget_debug"], "Debug", widget_settings)
settings_block(ids["cfg_widget_release"], "Release", widget_settings)
w("/* End XCBuildConfiguration section */")
w("")
w("/* Begin XCConfigurationList section */")
for key, label, debug, release in [
    ("list_project", 'PBXProject "Cigrate"', "cfg_project_debug", "cfg_project_release"),
    ("list_app", 'PBXNativeTarget "Cigrate"', "cfg_app_debug", "cfg_app_release"),
    ("list_widget", 'PBXNativeTarget "CigrateWidget"', "cfg_widget_debug", "cfg_widget_release"),
]:
    w(f"\t\t{ids[key]} /* Build configuration list for {label} */ = {{")
    w("\t\t\tisa = XCConfigurationList;")
    w("\t\t\tbuildConfigurations = (")
    w(f"\t\t\t\t{ids[debug]} /* Debug */,")
    w(f"\t\t\t\t{ids[release]} /* Release */,")
    w("\t\t\t);")
    w("\t\t\tdefaultConfigurationIsVisible = 0;")
    w("\t\t\tdefaultConfigurationName = Release;")
    w("\t\t};")
w("/* End XCConfigurationList section */")
w("\t};")
w(f"\trootObject = {ids['project']} /* Project object */;")
w("}")

BUILDABLE = f"""<BuildableReference
               BuildableIdentifier = "primary"
               BlueprintIdentifier = "{ids['app_target']}"
               BuildableName = "Cigrate.app"
               BlueprintName = "Cigrate"
               ReferencedContainer = "container:Cigrate.xcodeproj">
            </BuildableReference>"""
SCHEME = f"""<?xml version="1.0" encoding="UTF-8"?>
<Scheme
   LastUpgradeVersion = "1600"
   version = "1.7">
   <BuildAction
      parallelizeBuildables = "YES"
      buildImplicitDependencies = "YES">
      <BuildActionEntries>
         <BuildActionEntry
            buildForTesting = "YES"
            buildForRunning = "YES"
            buildForProfiling = "YES"
            buildForArchiving = "YES"
            buildForAnalyzing = "YES">
            {BUILDABLE}
         </BuildActionEntry>
      </BuildActionEntries>
   </BuildAction>
   <TestAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      shouldUseLaunchSchemeArgsEnv = "YES">
   </TestAction>
   <LaunchAction
      buildConfiguration = "Debug"
      selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB"
      selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB"
      launchStyle = "0"
      useCustomWorkingDirectory = "NO"
      ignoresPersistentStateOnLaunch = "NO"
      debugDocumentVersioning = "YES"
      debugServiceExtension = "internal"
      allowLocationSimulation = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
            {BUILDABLE}
      </BuildableProductRunnable>
   </LaunchAction>
   <ProfileAction
      buildConfiguration = "Release"
      shouldUseLaunchSchemeArgsEnv = "YES"
      savedToolIdentifier = ""
      useCustomWorkingDirectory = "NO"
      debugDocumentVersioning = "YES">
      <BuildableProductRunnable
         runnableDebuggingMode = "0">
            {BUILDABLE}
      </BuildableProductRunnable>
   </ProfileAction>
   <AnalyzeAction
      buildConfiguration = "Debug">
   </AnalyzeAction>
   <ArchiveAction
      buildConfiguration = "Release"
      revealArchiveInOrganizer = "YES">
   </ArchiveAction>
</Scheme>
"""

# 列在这里的文件都得真的在，免得漏加、写错名字要等云端编译才发现
missing = [path for path in
           [os.path.join(root, "app", "Cigrate", name)
            for name in APP_FILES + CATALOGS + [PRIVACY, "Info.plist", "Assets.xcassets", "Cigrate.entitlements"]]
           + [os.path.join(root, "app", "CigrateWidget", name)
              for name in WIDGET_FILES + [CITY, "Info.plist", "CigrateWidget.entitlements"]]
           + [os.path.join(root, "core", "Sources", "CigrateCore", name) for name in CORE_FILES]
           + [os.path.join(root, "app", CITY)]
           if not os.path.exists(path)]
if missing:
    raise SystemExit("这些文件不存在：\n" + "\n".join(missing))
# 反过来：目录里有、这里没列的源码不会被编进去
for folder, listed in [(os.path.join(root, "app", "Cigrate"), APP_FILES),
                       (os.path.join(root, "app", "CigrateWidget"), WIDGET_FILES),
                       (os.path.join(root, "core", "Sources", "CigrateCore"), CORE_FILES)]:
    extra = sorted(set(name for name in os.listdir(folder) if name.endswith((".swift", ".metal"))) - set(listed))
    if extra:
        raise SystemExit(f"{folder} 里这些文件没列进 gen_project.py：{', '.join(extra)}")

os.makedirs(os.path.join(proj_dir, "xcshareddata", "xcschemes"), exist_ok=True)
with open(os.path.join(proj_dir, "project.pbxproj"), "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(L) + "\n")
with open(os.path.join(proj_dir, "xcshareddata", "xcschemes", "Cigrate.xcscheme"), "w", encoding="utf-8",
          newline="\n") as f:
    f.write(SCHEME)
print("ok", ids["app_target"], len(L), "lines")
