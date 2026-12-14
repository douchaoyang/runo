# 鲁诺行车（iOS）

连接鲁诺行车记录仪热点，查看实时画面与设备录像、下载到本地。

## 功能

1. 首页提示 Wi‑Fi（SSID / 密码），跳转系统设置手动连接
2. 连接固定网关 `192.168.100.1`
3. RTSP 实时预览与录像回放（`media_kit`；排查见 `docs/rtsp_troubleshooting.md`）
4. 设备 / 本地录像列表（图标+文件名）与播放、下载
5. 设置：格式化 SD、校时、画面翻转、问题记录开关

本轮改动后的真机验收项：[`docs/field_test_checklist.md`](docs/field_test_checklist.md)。

## 开发

```bash
fvm flutter pub get
fvm flutter run
```

仅 iOS 15+。详见 `docs/apk_real_urls.md`。
