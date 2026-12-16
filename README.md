# 鲁诺行车（iOS）

连接鲁诺行车记录仪热点，浏览设备录像、下载到本地并播放。本 App 不做实时预览。

## 功能

1. 首页提示 Wi‑Fi（SSID / 密码），跳转系统设置手动连接；可一键复制 RTSP 地址，粘贴到 VLC 等应用查看实时画面
2. 连接固定网关 `192.168.100.1`
3. 设备 / 本地录像列表，播放（`vlc_player`）、下载、分享、删除
4. 设置：同步设备时间

## 开发

Flutter 版本由 FVM 固定为 `3.44.9`（见 `.fvmrc`）。

```bash
fvm flutter pub get
fvm flutter run
```

设备协议与地址见 [`docs/apk_real_urls.md`](docs/apk_real_urls.md)。
