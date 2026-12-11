# 鲁诺行车记录仪协议（APK 逆向）

来源：`com.runo.drivingguard.android`（鲁诺行车卫士）APK。  
解包目录：`/tmp/runo_apk_analysis`（`classes.dex` / `classes2.dex` / `libdemo.sdk.so`）。

**完整可验证地址表（优先看这个）：[`apk_real_urls.md`](./apk_real_urls.md)**

## 逆向方法与局限（诚实说明）

| 做了什么 | 没做成什么 |
|----------|------------|
| 解压 APK，抽 DEX/SO 字符串与类名 | 本机无 JRE，**未能跑 jadx 出完整 Java 源码** |
| 对齐公开 [Avadesign DP104 API](https://www.avadesign.com.tw/wp-content/uploads/2017/12/DP104_API.pdf) | `LoggerSDCard*` / `LoggerDownloadManager` 字节码级调用图未完整还原 |
| 确认文件入口 `/link/`、下载 URL 格式串、RTSP path | `/link/` **目录 HTML/JSON 具体结构**仍缺真机采样 |

因此：控制面/实时流置信度高；**文件列表解析细节仍是推断 + 通用目录爬取**。

## 两套「网页」不要混

真机 Safari 打开 `http://192.168.100.1/` 看到的是固件 **调试命令面板**  
（`the dvr www-server is ok` / 更新应用程序 / 运行命令）。

→ 详见 [`device_www_panel.md`](./device_www_panel.md)。  
→ **安卓 App 不用这页列录像**；App 用 `/link/` + RTSP + CGI。

## 连接模型（安卓实际路径）

1. 记录仪开 Wi‑Fi AP（密码线索 `88888888`，见文件名提示）。
2. 手机加入热点；网关硬编码主地址 `192.168.100.1`（另有 `192.168.63.9` 的 `cgi-bin`）。
3. SDK：`com.demo.sdk`（`Lx520` / `Controller` / `Player` / `Scanner` / `EasyConfig`）。
4. 原生：`libdemo.sdk.so`（`JniRtspClient` / Live555 系 RTSP）。
5. SD 卡浏览：`LoggerSDCardFoldersActivity` → `LoggerSDCardFilesActivity` → `LoggerDownloadManager`。
6. UI 分栏资源：`fm_logger_sdcar_video` / `photo` / `event`（视频 / 照片 / 事件）。

## 网关与基址（DEX 原串）

| 字符串 | 用途 |
|--------|------|
| `http://192.168.100.1` | 主网关 |
| `http://192.168.100.1/link/{folder}/{file}` | 单文件直链（裸 `/link/` 真机 404） |
| `http://192.168.100.1/param.cgi?` | 参数 CGI（列目录/文件） |
| `http://192.168.100.1/cgi-bin/param.cgi?` | 参数 CGI（备用路径） |
| `http://192.168.63.9/cgi-bin/param.cgi?` | 备用网关 CGI |
| `http://192.168.100.1%s%s%s%s%s%s%s%s` | **仅校时**（`UpdateDeviceTime`），非下载 |

Bean 字段：`folderName` / `folderIndex` / `downloadUrl` / `getRemoteFileTime`。  
方法线索：`listFolders` / `listFiles` / `getDownloadUrl` / `getFileUrlByFileName`。

## 实时流（RTSP）

| Path | 说明 |
|------|------|
| `/cam1/h264` | 主码流（优先） |
| `/cam1/h264-1` | 辅码流 |
| `/cam1/mpeg4` | MPEG4 主 |
| `/cam1/mpeg4-1` | MPEG4 辅 |

示例：`rtsp://192.168.100.1/cam1/h264`（Avadesign 文档默认端口 554）。

## HTTP CGI（DEX + Avadesign）

### param.cgi

| 请求 | 用途 |
|------|------|
| `...?action=list&group=login` | 登录/状态 |
| `...?action=update&group=login&username=admin&password=` | 登录更新 |
| `...?action=update&group=wifi&...&ssid=` | AP SSID |
| `...?action=update&group=wifi&sta_ssid=` | STA SSID |
| `/cgi-bin/param.cgi?action=writeDate&Date=` | 校时 |

### server.command

| 请求 | 用途 |
|------|------|
| `command=get_online` | 在线（SDK 另有符号 `Get_Online`） |
| `command=get_wifilist` | Wi‑Fi 列表 |
| `command=reload_config` | 重载配置 |
| `command=set_resol&type=h264&pipe=` | 分辨率 |
| `command=start_record_pipe&type=h264&pipe=` | 开始录像 |
| `command=stop_record&type=h264&pipe=` | 停止录像 |
| `command=is_pipe_record&type=h264&pipe=` | 是否在录 |

响应惯例：`Content-Type: application/json`，`{"value":"..."}`。

### SkyEye（校时/报警）

- `/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=`
- `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read|write&ActItem=SCHEDULE...`

## 文件列表与下载（安卓源码级，已校正）

真机验证：`GET /link/` → **404**（目录本身不可列）。  
`/link/` 只作为**单文件直链前缀**，不是列表入口。

### 列目录（`LoggerSDCardFoldersActivity`）

```
GET http://192.168.100.1/param.cgi?action=list&group=videodir&fmt=link&pipe=0&type=0
# 失败再试 /cgi-bin/param.cgi?...
```

响应：Gson → `List<LoggerRemoteFolderResult>`，字段 `folder`。

### 列文件（`LoggerSDCardFilesActivity`）

```
GET http://192.168.100.1/param.cgi?action=list&group=file&fmt=link&pipe=0&type=0&folder={folderName}
```

响应：`List<LoggerRemoteFileResult>`，字段 `folder` + `filename`。

### 播放 / 下载 URL（`LoggerSDCarFileListAdapter`）

```
http://192.168.100.1/link/{folder}/{filename}
```

### 曾误读

`http://192.168.100.1%s%s%s%s%s%s%s%s` 用于**校时**（`UpdateDeviceTime`），不是下载拼 URL。

本项目 iOS 已按上述 CGI 列目录/文件，再拼 `/link/{folder}/{file}` 下载；**不实现**根页「运行命令 / 更新应用程序」。

## 云端（与本地 SD 无关）

另有 `http://financeapi.runocloud.com:8989/` 及轨迹/购买等模块——**本地 Wi‑Fi 取录像不依赖它**。

## iOS 客户端应对策略

```
1. 用户保存 SSID + 密码，手动加入热点
2. 直接使用网关 192.168.100.1（可改），不依赖「扫描」成功
3. 本地 HTTP 走原生 URLSession（禁止蜂窝），避免无互联网热点路由到蜂窝
4. 实时：rtsp://{host}/cam1/h264
5. 列表：GET /link/ …；下载：拼出的 HTTP 文件 URL
6. 根页 / 仅作连通性旁证，不当业务入口
```
