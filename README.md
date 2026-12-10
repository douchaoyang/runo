# 鲁诺行车（iOS）

鲁诺行车记录仪：查看实时画面、按日期浏览/下载录像、全屏系统播放器播放与系统分享。

- Flutter：**3.44.9**（FVM）
- 协议说明：[docs/protocol.md](docs/protocol.md)
- 上车验收：[docs/field_verify_checklist.md](docs/field_verify_checklist.md)

## 功能概览

1. 首次手动填写 Wi‑Fi SSID/密码并本地保存，设置中可改
2. 加入热点并探测 `192.168.100.1`
3. RTSP 实时预览（media_kit）
4. 设备/本地录像按日期归档（新→旧），支持刷新与下载
5. 视频播放器

## 开发说明

Android APK 仅作协议逆向参考。不包含本地 Mock 网关。
