# APK 真实设备地址清单（供真机验证）

来源：`apk-file/鲁诺行车卫士 密码 88888888.apk`  
方法：**jadx 1.5.1 反编译出完整 Java 源码**（JDK 17，经代理下载），逐文件核对。
核心源码：`Constance` / `LocalWIFI` / `LoggerMainActivity` / `LoggerSDCardFoldersActivity` /
`LoggerSDCardFilesActivity` / `LoggerSDCarFileListAdapter` / `NetUtil` / `demo.sdk.Player` / `Lx520`。  
日期：2026-12-11

> 本文件取代早先基于字符串/androguard 的版本。**重要修正**：安卓有 SK/RK 两种机型，
> 路径和认证都不同；此前文档没写这点。

---

## 0. 机型判定（SK / RK）— 先做这一步

`LoggerMainActivity.checkDevice()`：

```
GET http://192.168.100.1/cgi-bin/param.cgi?action=test        （无认证）
  响应以 "true" 开头  → isRK = false  （SK 机型）
  其它（含空/404/非 true）→ isRK = true   （RK 机型）
```

| | SK（`isRK=false`） | RK（`isRK=true`） |
|---|---|---|
| 业务入口 `Constance` | `BASE_URL_SK = http://192.168.100.1/cgi-bin/param.cgi?` | `BASE_URL_RK = http://192.168.100.1/param.cgi?` |
| 认证 | **无** | **HTTP Basic `admin:admin`**（`NetUtil.get(..., true)`） |
| 影响 | 列目录 / 列文件 / 校时 | 列目录 / 列文件 / 校时（SkyEye 分支） |

> `NetUtil.get` 的第 4 个参数 `true` = 加 `Authorization: Basic base64("admin:admin")`。
> `Basic YWRtaW46YWRtaW4=`

---

## 1. 网关与常量

| 常量 | 值 | 出处 |
|------|----|------|
| 主网关 | `192.168.100.1` | `LocalWIFI.ROUTE_IP`、`Constance.BASE_HOST_OLD` |
| RTSP 端口 | `554` | `LocalWIFI.PORT` |
| 账号 / 密码 | `admin` / `admin` | `LocalWIFI.USER_NAME/USER_PASSWORD`；`LoggerMainActivity` 设给 `Module` |
| 备用 CGI | `http://192.168.63.9/cgi-bin/param.cgi?` | `Constance.BASE_URL`（仅设置页：格式化/改密/版本） |
| 热点名前缀 | `Runo_` | `Constance.WIFI_NAME` |

---

## 2. 本 App 必测

### 2.1 判型 / 连通

| # | URL | 期望 |
|---|-----|------|
| A0 | `http://192.168.100.1/cgi-bin/param.cgi?action=test` | 响应体：以 `true` 开头=SK，否则 RK（**记录响应原文**） |
| A1 | `http://192.168.100.1/` | 200，调试页 `the dvr www-server is ok`（真机已证） |
| A2 | `http://192.168.100.1/server.command?command=get_online` | 可选 |

### 2.2 列录像目录（`LoggerSDCardFoldersActivity`）

参数顺序（原文 `put`）：`action=list` `group=videodir` `fmt=link` `pipe=0` `type=0`

| 机型 | URL | 认证头 |
|------|-----|--------|
| SK | `http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0` | 无 |
| RK | `http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0` | `Authorization: Basic YWRtaW46YWRtaW4=` |

响应：Gson `List<LoggerRemoteFolderResult>`，字段仅 **`folder`**：

```json
[{"folder":"..."}]
```

### 2.3 列目录内文件（`LoggerSDCardFilesActivity`）

参数：`action=list` `group=file` `fmt=link` `pipe=0` `type=0` `folder={folderName}`

| 机型 | URL | 认证头 |
|------|-----|--------|
| SK | `http://192.168.100.1/cgi-bin/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder={folder}` | 无 |
| RK | `http://192.168.100.1/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder={folder}` | Basic admin:admin |

响应：Gson `List<LoggerRemoteFileResult>`，字段 **`folder`**、**`filename`**：

```json
[{"folder":"...","filename":"..."}]
```

> `NetUtil.get` 会把 `k=v&` 依次拼接，末尾去掉最后一个 `&`；参数值**不做 URL 编码**。

### 2.4 单文件下载 / 播放（`LoggerSDCarFileListAdapter`）

```
"http://192.168.100.1/link/" + folder + "/" + filename
```

- 下载（`DownloadUtil` / `NetUtil.download`）与播放（`GSYVideoPlayerActivity`）**均不带认证头**。
- 裸 `http://192.168.100.1/link/` → **404**（真机已证，与源码吻合：它只是单文件前缀）。

### 2.5 文件名 → 时间（`formatTime` / `drawNumFromFileName`）

`formatTime(filename)`：

1. 按 `_` 切分，**必须恰好 3 段**，否则不显示时间；
2. 第 2 段是 8 位日期 `YYYYMMDD`；
3. 第 3 段长度为 **10**，取前 6 位为 `HHMMSS`（末 4 位忽略，扩展名之前）；
4. 注意：`split("_")` 作用于**含扩展名的完整文件名**，所以第 3 段形如 `HHMMSSxxxx.mp4`；
   安卓是先判 `length()==10`，扩展名会使其不为 10——**真实文件名可能无扩展名在该字段内或有特殊形态，待采样确认**。

`drawNumFromFileName`：只保留文件名主体里的数字字符，加回扩展名，用作显示名和下载保存名。

### 2.6 实时预览 RTSP（`Player.play`）

```
有账号：rtsp://admin:admin@192.168.100.1:554/cam1/h264
无账号：rtsp://192.168.100.1:554/cam1/h264
```

| Pipe | path |
|------|------|
| H264_PRIMARY | `/cam1/h264` |
| H264_SECONDARY | `/cam1/h264-1` |
| MJPEG_PRIMARY | `/cam1/mpeg4` |
| MJPEG_SECONDARY | `/cam1/mpeg4-1` |

`LoggerMainActivity.initVideo()`：`setModuleIp("192.168.100.1")`、`setUsername/Password("admin")`、
`setPlayerPort(554)`、`player.setTimeout(10000)` → 安卓**是带账号密码播的**。

---

## 3. SDK 控制面（`com.demo.sdk.Lx520`，拼 `http://{ip}` + path）

本 App 暂不用，供查阅：

| Path | 方法 |
|------|------|
| `/server.command?command=get_online` | `Get_Online` |
| `/server.command?command=get_wifilist` | `Get_Ssid_List` |
| `/server.command?command=reload_config` | `Reload` |
| `/server.command?command=set_resol&type=h264&pipe=` | `changeVideoResolution` |
| `/server.command?command=start_record_pipe&type=h264&pipe=` | `startSdReaord` |
| `/server.command?command=stop_record&type=h264&pipe=` | `stopSdReaord` |
| `/server.command?command=is_pipe_record&type=h264&pipe=` | `isRecord` |
| `/param.cgi?action=list&group=login` | `Get_Password` |
| `/param.cgi?action=update&group=login&username=admin&password=` | `Set_Password` |
| `/param.cgi?action=update&group=login&username=` | `updatePassword` |
| `/param.cgi?action=update&group=wifi&dhcp=0&network_type=1&ssid=` | `joinWifi` |
| `/param.cgi?action=update&group=wifi&sta_ssid=` | STA |
| `/param.cgi?action=update&group=xgpush&xg_devname=` | 推送名 |
| `/param.cgi?action=remove&group=userlogin&username=abcde_adsfadf_user100` | `checkPassword` 相关 |
| `/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=` | 校时（RK） |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read&ActItem=SCHEDULE` | 报警读 |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=write&btnType=Apply&ActItem=SCHEDULE&SCH0_Enable=` | 报警写 |

---

## 4. 设置 / 运维（本 App 不实现）

| URL | 出处 |
|-----|------|
| `http://192.168.63.9/cgi-bin/param.cgi?action=format` | `LoggerSettingMainPresenter.format`（格式化 SD） |
| `http://192.168.63.9/cgi-bin/param.cgi?action=update&type=wifi&pwd={pwd}` | `LoggerSetWifiPsdPresenter`（改热点密码） |
| `http://192.168.63.9/cgi-bin/param.cgi?action=getversion` | `LoggerAboutActivity` |

### 校时（`UpdateDeviceTime`）

模板 `"http://192.168.100.1%s%s%s%s%s%s%s%s"`（此前误认为下载 URL，**实为校时**）：

- 非 RK：`/cgi-bin/param.cgi?action=writeDate&Date=` + `yyyy` `MM` `dd` + `&Hour=HH` `&Minute=mm` `&Second=ss` + `&SetNow=0&TimeZone=GMT-0800`
- RK：`//SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=` + 同上 + `&SetNow=1&TimeZone=GMT-1:00`

> 注意：该处 `isRK` 的分支与列表相反（非 RK 走 `/cgi-bin/param.cgi`）。以源码为准。

---

## 5. 固件 www 调试页（非 App 拼出）

`http://192.168.100.1/`：更新应用程序 / 运行命令的运维页，仅作连通旁证。详见 `device_www_panel.md`。

---

## 6. 手机验证清单（不用电脑，结果截图发回即可）

所有地址都是只读的 GET（列表 / 下载 / 判型），不会改动记录仪设置。**不要**去点 §4 里的 `action=format` / `update` 等地址。

### 准备

1. 手机连上记录仪 Wi‑Fi（名字以 `Runo_` 开头）。弹出“无法连接互联网”时选 **仍然使用 / 保持连接**。
2. 临时**关闭蜂窝数据**（设置 → 蜂窝网络 → 关），避免请求被切到流量。测完再打开。
3. 用 **Safari** 逐个输入下面的地址，每步截一张图。Safari 会直接显示返回的原文（JSON 文本）。

### A0 判型（第一步，决定后面用哪组地址）

输入：`http://192.168.100.1/cgi-bin/param.cgi?action=test`

- 页面文字以 `true` 开头 → **SK 机型**，后面用 `cgi-bin` 那组地址。
- 弹出“用户名 / 密码”登录框，或页面显示 401 / 空白 / 其它内容 → **RK 机型**，后面用 `/param.cgi` 那组地址，登录框输入 `admin` / `admin`。

### B 录像目录列表

- SK：`http://192.168.100.1/cgi-bin/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0`
- RK：`http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0`（登录框输 `admin` / `admin`）

截图。从结果里抄下一个 `folder` 的值，记为 `FOLDER`。

### C 目录内文件列表（最关键：拿到文件名实样）

- SK：`http://192.168.100.1/cgi-bin/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder=FOLDER`
- RK：`http://192.168.100.1/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder=FOLDER`

把 `FOLDER` 换成 B 步抄下的值（中文或空格 Safari 会自动编码，不用管）。截图，并**看清 `filename` 的原文**，包括有没有扩展名、`_` 分了几段。

### D 单个文件能否取到

输入：`http://192.168.100.1/link/FOLDER/FILENAME`（替换成 C 步的两个值）

- Safari 开始播放或弹出下载/预览 → 通过（看到开始就可以取消，不必下完）。
- 显示 404 或无法打开 → 截图记录。

### E 实时画面（RTSP）

Safari 打不开 RTSP，手机上用 App Store 免费的 **VLC**：

- 打开 VLC → 菜单（或“+”）→ **打开网络串流**，输入：`rtsp://admin:admin@192.168.100.1:554/cam1/h264`
- 有画面 → 通过；黑屏/报错 → 把 `admin:admin@` 去掉再试一次，截图。
- 也可以直接用 App 的“实时预览”页面测（更接近最终效果）。

### 验证勾选

- [ ] A0 判型结果截图（true 开头 = SK；否则 RK）
- [ ] B 目录列表截图（`folder` 形状）
- [ ] C 文件列表截图（`filename` 实样，核对 §2.5 的 3 段规则与扩展名）
- [ ] D 单文件是否开始播放/下载
- [ ] E RTSP 是否有画面（账号版 / 无账号版各是什么结果）

把截图发回来，我据此核对文件名时间规则、SK/RK 判型，并更新代码。

---

## 7. 本 App 代码映射

| 功能 | 代码 | 对应 |
|------|------|------|
| 判型 | `DeviceClient.detectKind` | §0 / A0 |
| 列目录/文件 URL + Basic | `DeviceEndpoints.listVideoDirs/listFilesInFolder/authHeaders` | §2.2/2.3 |
| 直链 | `DeviceEndpoints.fileUrl` | §2.4 |
| 文件名时间 | `CgiListParser.parseRecordedAt` | §2.5 |
| RTSP | `DeviceEndpoints.rtspLive` | §2.6 |
| 原生带头请求 | `AppDelegate.localGet(headers:)` | NetUtil Basic |
