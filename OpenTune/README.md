# OpenTune — 免费全平台听歌 iOS App（可打包 IPA）

自建的多源聚合音乐播放器：一次搜索，同时打 6 个音源，合并去重后直接播放。
纯 SwiftUI + AVFoundation，无第三方依赖，无广告，无登录。

## 音源矩阵

| 音源 | 授权 | 曲目完整度 | 需要 Key |
|---|---|---|---|
| Apple iTunes 目录 | 公开搜索 API | 30 秒试听 + 高清封面 + 完整元数据 | 否 |
| Deezer | 公开 API | 30 秒试听 + 封面 | 否 |
| Audius | 去中心化，官方开放 | **完整曲目 mp3 流** | 否 |
| Jamendo | CC 授权独立音乐 | **完整曲目** | 免费注册 client_id |
| Archive.org (etree/LMA) | 公版 / 现场录音 | **完整曲目** | 否 |
| 自定义聚合源 | 你自己的服务 | **任意曲库（含网易云/QQ/酷狗）** | 你自己的接口 |

第 6 项是"市面上所有音乐"的入口：任何返回 JSON 数组的搜索接口都能接，
内置 Meting API、Navidrome、Subsonic、自建 Node 代理的字段映射。

## 打包 IPA

### 方式 A：有 Mac

```bash
brew install xcodegen        # 只需一次
cd OpenTune
chmod +x build_ipa.sh
./build_ipa.sh               # 产出 build/OpenTune.ipa
```

### 方式 B：没有 Mac（GitHub Actions 云编译）

把本目录推到 GitHub 仓库，Actions 里的 **Build IPA** 会自动跑完并上传
`OpenTune-unsigned.ipa` 制品，直接下载。

### 方式 C：Xcode 手动

1. `xcodegen generate` 生成 `OpenTune.xcodeproj`
2. 打开工程 → Signing & Capabilities → 选自己的 Apple ID Team
3. Product → Archive → Distribute App → Development → 导出 ipa

## 安装到 iPhone

| 工具 | 适用 | 说明 |
|---|---|---|
| **TrollStore** | A12–A15，iOS 14.0–16.6.1 | 直接装未签名 ipa，永久有效 |
| **Sideloadly / AltStore / SideStore** | 全机型 | 用 Apple ID 自签，7 天续签一次 |
| **越狱设备** | checkra1n / palera1n | `ldid -S` 重签后 scp 到 /Applications |
| **企业证书** | 任意 | 用 ExportOptions.plist 改 method 为 enterprise 重签 |

未签名 ipa 结构就是标准 `Payload/OpenTune.app`，任何签名工具都能吃。

## 使用

1. 搜索框输入歌名/歌手 → 多源并发 → 结果按"可完整播放"优先排序
2. 橙色「试听」标签 = 只有 30 秒（Apple / Deezer 来源）
3. 想听完整版：我的 → 自定义聚合源 → 填入你的接口
4. 后台播放、锁屏控制、耳机线控、CarPlay 全部可用（已声明 `UIBackgroundModes: audio`）

### 自定义源配置示例（Meting API）

```
根地址:  https://your-meting.host
搜索路径: /api?server=netease&type=search&id=
```

### 自定义源配置示例（Navidrome）

```
根地址:  https://music.your.domain
搜索路径: /rest/search3?u=USER&p=PASS&v=1.16.1&c=OpenTune&f=json&query=
```
返回体若是 `{ "subsonic-response": { "searchResult3": { "song": [...] } } }`，
在 SettingsView 里把解析路径指向 `searchResult3.song` 即可（字段映射默认 name/artist/album/url/pic）。

## 已知限制

- Apple / Deezer 只给 30 秒预览，这是它们的 API 契约
- Audius 曲库以独立音乐人为主，主流热歌覆盖靠自定义源
- 未签名 ipa 在非 TrollStore 设备上必须自签，这是 iOS 签名机制决定的

## 图标

`make_icon.py` 用 Pillow 生成 1024×1024 AppIcon：

```bash
python3 make_icon.py    # 输出 Sources/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
```

## 目录

```
OpenTune/
├── project.yml            XcodeGen 工程描述
├── build_ipa.sh           一键打包脚本（Mac）
├── ExportOptions.plist    签名导出配置
├── .github/workflows/ios.yml  云端编译
└── Sources/
    ├── OpenTuneApp.swift  入口 + 音频会话
    ├── Models.swift       Song / Playlist
    ├── HTTP.swift         网络层
    ├── Sources.swift      6 个音源适配器
    ├── SearchEngine.swift 并发聚合 + 去重 + 补源
    ├── PlayerEngine.swift AVPlayer + 锁屏 + 队列
    ├── Stores.swift       配置 / 收藏 / 历史持久化
    ├── RootView.swift     Tab + 迷你播放条
    ├── SearchView.swift   搜索页
    ├── NowPlayingView.swift 播放页
    └── SettingsView.swift 设置 / 收藏 / 发现
```
