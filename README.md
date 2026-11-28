# 鲸鱼记账 · Whale Ledger

一款本地记账 App，风格对标鲨鱼记账那类「一屏记一笔」的工具：支出/收入双记账、九宫格分类、月度汇总、预算进度、分类排行，数据只存本机。

Flutter 单代码库，iOS / Android / Web 三端同源，`ios/` 下是可直接编译的 Xcode 工程。

## 功能

- **明细页**：月份切换、本月支出/收入/结余、预算进度条（超支变红）、按日分组的流水、左滑删除
- **记一笔**：支出/收入切换、自定义数字键盘（限 2 位小数）、九宫格分类、备注、日期（可选历史日、中文日期选择器）、保存即时入库
- **统计页**：月份切换、支出/收入切换、分类排行条形图（真实百分比）
- **我的**：月预算设置、清空全部账单、隐私说明（不联网、不上传、无账号）

## 技术要点

- 状态用 `ValueNotifier` + `ValueListenableBuilder`，无第三方状态库
- 持久化用 `shared_preferences`，整账本序列化为一段 JSON，写入即落盘
- Material 3，种子色 `#1E6FD9`；中文界面走 `GlobalMaterialLocalizations.delegates`
- 金额一律 `double` + 两位小数展示，记录 id 用微秒时间戳保证唯一

## 跑起来

```powershell
cd C:\Users\Administrator\Doubao\chats\2026-11-28\new-chat\whale_ledger
flutter pub get
flutter run -d chrome            # 浏览器预览
flutter run -d <安卓设备id>       # 安卓真机热重载
flutter build apk --release      # 安卓安装包
```

想直接看到带示例账目的界面（演示模式）：

```powershell
flutter run -d chrome --dart-define=DEMO=true
```

## 出 IPA

Windows 编不了 iOS——`flutter build ios` 在本机会直接报 `Could not find a subcommand named "ios"`，因为 iOS 构建命令只在 macOS 上注册。三条路：

1. **一键脚本**（推荐）：先 `gh auth login` 一次，然后

   ```powershell
   powershell -ExecutionPolicy Bypass -File .\build-ipa.ps1
   ```

   脚本会自动建私有仓库、推送、触发云端 macOS 构建、等待结束，把 ipa 下到 `.\ipa\`。当前这台机器 `github.com` 不通（只有 `api.github.com` 通），需要先开代理或换网络。

2. **网页触发**：把本目录推到 GitHub，仓库 Actions 页面点 `Build iOS IPA`，跑完在 artifact 里下载 `WhaleLedger-unsigned-ipa`。

3. **有一台 Mac**：`flutter build ipa --release`，或在 Xcode 里 Archive。

无签名 ipa 想装到 iPhone：AltStore / Sideloadly 用自己 Apple ID 自签（免费账号 7 天）。要正式分发，需在仓库 secrets 配置 `P12_BASE64`、`P12_PASSWORD`、`PROVISION_BASE64`、`KEYCHAIN_PASSWORD`、`APPLE_TEAM_ID`，并把变量 `ENABLE_SIGNED` 设为 `true`，流水线出 App Store 版签名 ipa。

## 目录

```
whale_ledger\
├── lib\
│   ├── main.dart               # 入口、主题、底部导航
│   ├── preview_add.dart        # 仅用于截「记一笔」页的独立入口
│   ├── models\transaction.dart
│   ├── data\categories.dart    # 14 个分类（支出 9 / 收入 5，含图标与配色）
│   ├── store\ledger_store.dart # 账本、持久化、统计、演示数据
│   ├── pages\                  # home / add / stats / settings
│   └── widgets\empty_hint.dart
├── test\widget_test.dart       # 5 个测试：统计口径、跨月、删除、持久化、启动
├── ios\ android\ web\          # 三端原生工程
├── .github\workflows\ios-ipa.yml
└── build-ipa.ps1
```

## 验证记录

- `flutter analyze` → **0 问题**
- `flutter test` → **5 个测试全部通过**（含跨月不串月、重启后数据仍在）
- `flutter build web --release` → 成功，约 37 秒
- 三个页面均用 DevTools 设备模拟（402×874 @2x）实拍验证，无溢出、无裁切

## 已知取舍

- 数据存在 `shared_preferences`，卸载 App 即清空；要长期留存可加 iCloud 同步或导出
- 未做多账本、周期账单、票据拍照、多币种——按需再加
- 统计用条形排行而非饼图，避免引入图表库依赖
