# APK 真实设备地址清单（供真机验证）

来源：`apk-file/鲁诺行车卫士 密码 88888888.apk`  
手段：androguard 反编译 `com.runo.drivingguard` + `com.demo.sdk` 中实际拼 URL / `NetUtil.get` / `String.format` 的代码。  
日期：2026-12-11

说明：

- 下列均为 **明文完整或可拼出的本地设备地址**（非云端 `runocloud`）。
- 「本 App 需要」= iOS 鲁诺行车当前功能（连通、实时、列表、下载）会用到。
- 验证时手机须已加入记录仪 Wi‑Fi；建议用 Safari / curl，并打开「本地网络」权限后再测 App。

---

## 0. 网关主机

| 主机 | APK 出处 | 本 App |
|------|----------|--------|
| `192.168.100.1` | `Controller` / `Module` / SD 卡页硬编码；`setModuleIp("192.168.100.1")` | **需要（主）** |
| `192.168.63.9` | 设置页 format / 改 WiFi 密码 / getversion 走 `cgi-bin` | 可选备用 |

基址：

- `http://192.168.100.1`
- `http://192.168.100.1/param.cgi?`
- `http://192.168.100.1/cgi-bin/param.cgi?`
- `http://192.168.63.9/cgi-bin/param.cgi?`

---

## 1. 本 App 必测（连通 + 录像）

### 1.1 连通 / 存活

| # | 完整 URL | APK 出处 | 期望 |
|---|----------|----------|------|
| A1 | `http://192.168.100.1/` | 固件 www（非 App 拼出；真机已见调试页） | 200，含 `the dvr www-server is ok` |
| A2 | `http://192.168.100.1/server.command?command=get_online` | `Lx520.Get_Online` → path `/server.command?command=get_online` | 200，JSON 类 `{"value":...}` |
| A3 | `http://192.168.100.1/param.cgi?action=list&group=login` | `Lx520.Get_Password` | 200 |
| A4 | `http://192.168.100.1/cgi-bin/param.cgi?action=test` | `LoggerMainActivity`：`action=test` | 200（进主页探测） |

> 真机已确认：裸 `http://192.168.100.1/link/` → **404**（正常，见下）。

### 1.2 录像目录列表（安卓 SD 卡文件夹页）

类：`LoggerSDCardFoldersActivity`  
先试 `cgi-bin`，再试根下 `param.cgi`（参数相同）。

| # | 完整 URL |
|---|----------|
| B1 | `http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0` |
| B2 | `http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0` |

Query 字段（代码原文）：

```
action=list
group=videodir
fmt=link
pipe=0
type=0
```

期望：JSON 数组，元素含字段 **`folder`**  
（Gson → `List<LoggerRemoteFolderResult>`）

示例形态（推断，待采样）：

```json
[{"folder":"20241201"},{"folder":"20241202"}]
```

验证记录：把完整响应体保存到 `docs/captured/videodir.json`。

### 1.3 目录内文件列表

类：`LoggerSDCardFilesActivity`  
`folder` = 上一步某个 `folder` 值。

| # | 完整 URL（示例 folder=`20241201`） |
|---|-------------------------------------|
| C1 | `http://192.168.100.1/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder=20241201` |
| C2 | `http://192.168.100.1/cgi-bin/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder=20241201` |

Query 字段：

```
action=list
group=file
fmt=link
pipe=0
type=0
folder={folderName}
```

期望：JSON 数组，元素含 **`folder`** + **`filename`**  
（`LoggerRemoteFileResult`）

示例形态（推断）：

```json
[{"folder":"20241201","filename":"20241201123045_F.mp4"}]
```

验证记录：`docs/captured/file_list_{folder}.json`

### 1.4 单文件下载 / 播放 HTTP 直链

类：`LoggerSDCarFileListAdapter.onBindViewHolder`

```
http://192.168.100.1/link/ + folder + "/" + filename
```

| # | 完整 URL 模板 |
|---|---------------|
| D1 | `http://192.168.100.1/link/{folder}/{filename}` |

示例：

```
http://192.168.100.1/link/20241201/20241201123045_F.mp4
```

| 反例（不要当列表入口） | 真机结果 |
|------------------------|----------|
| `http://192.168.100.1/link/` | **404** |

文件名时间：安卓 `FileUtil.getRemoteFileTime` 按 `YYYYMMDDHHMMSS…` 解析。

### 1.5 实时预览 RTSP

类：`Player` / 直播页；`setModuleIp("192.168.100.1")`  
路径常量来自 SDK / DEX：

| # | 完整 URL | 说明 |
|---|----------|------|
| E1 | `rtsp://192.168.100.1/cam1/h264` | 主码流（优先） |
| E2 | `rtsp://192.168.100.1/cam1/h264-1` | 辅码流 |
| E3 | `rtsp://192.168.100.1/cam1/mpeg4` | MPEG4 主 |
| E4 | `rtsp://192.168.100.1/cam1/mpeg4-1` | MPEG4 辅 |

拼法：`"rtsp://" + ip + path`（path 为上表之一）。

---

## 2. SDK 控制面 path（挂在 `http://{ip}` 后）

`com.demo.sdk.Lx520` / `Controller` 用 `StringBuilder` 拼 `http://` + ip + 下列 path：

| Path | 方法线索 | 本 App |
|------|----------|--------|
| `/server.command?command=get_online` | `Get_Online` | 可选探测 |
| `/server.command?command=get_wifilist` | `Get_Ssid_List` | 不需要 |
| `/server.command?command=reload_config` | `Reload` | 不需要 |
| `/server.command?command=set_resol&type=h264&pipe=` + pipe | `changeVideoResolution` | 不需要 |
| `/server.command?command=start_record_pipe&type=h264&pipe=` + pipe | `startSdReaord` | 不需要 |
| `/server.command?command=stop_record&type=h264&pipe=` + pipe | `stopSdReaord` | 不需要 |
| `/server.command?command=is_pipe_record&type=h264&pipe=` + pipe | `isRecord` | 不需要 |
| `/param.cgi?action=list&group=login` | `Get_Password` | 可选 |
| `/param.cgi?action=update&group=login&username=admin&password=` + pwd | `Set_Password` | 不需要 |
| `/param.cgi?action=update&group=login&username=` + user | `updatePassword` 相关 | 不需要 |
| `/param.cgi?action=update&group=wifi&dhcp=0&network_type=1&ssid=` + ssid | `joinWifi` | 不需要 |
| `/param.cgi?action=update&group=wifi&sta_ssid=` + ssid | STA | 不需要 |
| `/param.cgi?action=update&group=xgpush&xg_devname=` + name | 推送名 | 不需要 |
| `/param.cgi?action=remove&group=userlogin&username=abcde_adsfadf_user100` | `checkPassword` 相关 | 不需要 |
| `/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=` + … | 校时（RK 分支） | 不需要 |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read&ActItem=SCHEDULE` | 报警读 | 不需要 |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=write&btnType=Apply&ActItem=SCHEDULE&SCH0_Enable=` + … | 报警写 | 不需要 |

完整示例（探测）：

```
http://192.168.100.1/server.command?command=get_online
http://192.168.100.1/param.cgi?action=list&group=login
```

---

## 3. 设置 / 运维（本 App 暂不实现，验证可选）

| # | URL / 拼法 | APK 出处 | 参数 |
|---|------------|----------|------|
| S1 | `http://192.168.63.9/cgi-bin/param.cgi?action=format` | `LoggerSettingMainPresenter.format` | `action=format` |
| S2 | `http://192.168.63.9/cgi-bin/param.cgi?action=update&type=wifi&pwd={pwd}` | `LoggerSetWifiPsdPresenter` | 改热点密码 |
| S3 | `http://192.168.63.9/cgi-bin/param.cgi?action=getversion` | `LoggerAboutActivity` | 版本 |
| S4 | 校时非 RK：`http://192.168.100.1` + `String.format("%s%s%s%s%s%s%s%s", …)` | `UpdateDeviceTime` | 见下 |
| S5 | 校时 RK：同上，前缀改为 `//SkyEye/ctrlServerConfig.ncgi?...` | `UpdateDeviceTime` + `LocalWIFI.isRK()` | 见下 |

### 校时完整拼法（`UpdateDeviceTime.updateTime`）

模板：`http://192.168.100.1%s%s%s%s%s%s%s%s`

**非 RK：**

1. `/cgi-bin/param.cgi?action=writeDate&Date=`
2. `yyyy`
3. `MM`（个位数前补 `0`）
4. `dd`（补零）
5. `&Hour=` / `&Hour=0` + H
6. `&Minute=` / `&Minute=0` + M
7. `&Second=` / `&Second=0` + S
8. `&SetNow=0&TimeZone=GMT-0800`

示例：

```
http://192.168.100.1/cgi-bin/param.cgi?action=writeDate&Date=20261211&Hour=08&Minute=30&Second=00&SetNow=0&TimeZone=GMT-0800
```

**RK：** 第 1 段改为 `//SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=`，第 8 段 `&SetNow=1&TimeZone=GMT-1:00`。

> 注意：历史上曾误把该 8 段 `%s` 模板当成下载 URL，已更正。

---

## 4. 固件 www 调试页（非 App 拼出）

| URL | 作用 | 本 App |
|-----|------|--------|
| `http://192.168.100.1/` | 「更新应用程序 / 运行命令」运维页 | 仅作连通旁证 |

详见 `device_www_panel.md`。

---

## 5. 验证清单（复制打勾）

连上记录仪 Wi‑Fi 后：

- [ ] A1 `GET /` → 调试页
- [ ] A2 `GET /server.command?command=get_online`
- [ ] A4 `GET /cgi-bin/param.cgi?action=test`
- [ ] B1 或 B2 `group=videodir` → 保存 JSON
- [ ] C1 或 C2 `group=file&folder=…` → 保存 JSON
- [ ] D1 `GET /link/{folder}/{filename}` → 能下/能播
- [ ] E1 `rtsp://192.168.100.1/cam1/h264` → 能预览
- [ ] （确认）`GET /link/` → 404

采样建议：

```bash
mkdir -p docs/captured
curl -sS "http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0" | tee docs/captured/videodir.json
# 将 folder 换成真实值
curl -sS "http://192.168.100.1/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder=FOLDER" | tee docs/captured/file_list.json
```

---

## 6. 本 App 代码映射

| 功能 | 代码 | 使用的真实地址 |
|------|------|----------------|
| 网关默认 | `DeviceEndpoints.primaryHost` | `192.168.100.1` |
| 列目录 | `listVideoDirs` | B1 / B2 |
| 列文件 | `listFilesInFolder` | C1 / C2 |
| 下载 URL | `fileUrl` | D1 |
| 实时 | `rtspLive` | E1 / E2 |
| 探测 | `probeUrls` | A1、A2、A3、B1/B2 |

---

## 7. DEX 原始字符串索引（核对用）

```
http://192.168.100.1
http://192.168.100.1/link/
http://192.168.100.1/param.cgi?
http://192.168.100.1/cgi-bin/param.cgi?
http://192.168.63.9/cgi-bin/param.cgi?
http://192.168.100.1%s%s%s%s%s%s%s%s
/server.command?command=get_online
/server.command?command=get_wifilist
/server.command?command=reload_config
/server.command?command=set_resol&type=h264&pipe=
/server.command?command=start_record_pipe&type=h264&pipe=
/server.command?command=stop_record&type=h264&pipe=
/server.command?command=is_pipe_record&type=h264&pipe=
/param.cgi?action=list&group=login
/param.cgi?action=update&group=login&username=
/param.cgi?action=update&group=login&username=admin&password=
/param.cgi?action=update&group=wifi&dhcp=0&network_type=1&ssid=
/param.cgi?action=update&group=wifi&sta_ssid=
/param.cgi?action=update&group=xgpush&xg_devname=
/param.cgi?action=remove&group=userlogin&username=abcde_adsfadf_user100
/cgi-bin/param.cgi?action=writeDate&Date=
/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=
//SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=
/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read&ActItem=SCHEDULE
/SkyEye/ctrlAlarmInConfig.ncgi?doAction=write&btnType=Apply&ActItem=SCHEDULE&SCH0_Enable=
/cam1/h264
/cam1/h264-1
/cam1/mpeg4
/cam1/mpeg4-1
rtsp://
videodir
```

另：列表请求的 `group=videodir` / `group=file` / `fmt=link` / `action=test|format|getversion` 等以 **方法内 `put(...)` 为准**（不一定以独立字面量出现在 string pool）。
