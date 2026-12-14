# APK 真实设备地址清单（真机采样）

来源：`鲁诺行车卫士` APK（jadx）+ 2026-03-20 手机 Safari / VLC 采样。  
**本机为 SK**：`action=test` → `true=dvr-720P@30,V100`。

---

## 已确认实样

| 项     | 实样                                                                                       |
| ------ | ------------------------------------------------------------------------------------------ |
| 判型   | `GET /cgi-bin/param.cgi?action=test` → `true=dvr-720P@30,V100`                             |
| 目录   | `[{"folder":"2026Y03M20D11H"}, …]`                                                         |
| 文件   | `{"folder":"/mnt/sd/video/pipe0/2026Y03M20D11H","filename":"RUNOREC_20260320_114202.mp4"}` |
| 直链   | `http://192.168.100.1/link/` + folder（去前导 `/`）+ `/` + filename → `/link/mnt/sd/...`（真机反馈勿用 `link//`） |
| 显示名 | `RUNOREC_20260320_110028.mp4` → `20260320_110028`                                          |
| RTSP   | `rtsp://192.168.100.1:554/cam1/h264`（无账号，VLC 可播）                                   |

> 插卡在电脑上看到的磁盘路径（如 `/video/pipe0/2026Y12M14D10H/`）**仅作文件名/目录名参考**，不等于 HTTP `/link/` 路径。HTTP 以设备 JSON 的 `folder`/`filename` + 安卓拼接为准。

## 业务 URL（SK，无认证）

- 目录：`http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0`
- 文件：`…&group=file&…&folder={短名如 2026Y03M20D11H}`
- 格式化：`…?action=format`
- 校时：`…?action=writeDate&Date=yyyyMMdd&Hour=&Minute=&Second=&SetNow=0&TimeZone=GMT-0800`

## App 连接提示（非协议）

- SSID：`Runo-HIXXXXXX`
- 密码：`88888888`
- 用户自行系统设置连 Wi‑Fi；App 不保存凭据。

## 手机验证勾选

- [x] A0 判型 SK
- [x] B 目录列表
- [x] C 文件列表（含 filename）
- [x] D 单文件可取
- [x] E VLC RTSP 可播
