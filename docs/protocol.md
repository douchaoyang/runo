# 鲁诺行车记录仪协议（APK 逆向）

来源：`com.runo.drivingguard.android` APK（鲁诺行车卫士）。  
备注：文件名中的「密码 88888888」为设备热点密码提示，APK 未加密。  
状态：基于 dex/so 字符串与 `com.demo.sdk`（Lx520）公开 CGI 惯例整理；**待上车真机校准**。

## 连接模型

1. 记录仪开启 Wi‑Fi AP（SSID 因机型而异，密码常见 `88888888`）。
2. 手机加入该热点后，设备网关一般为 `192.168.100.1`（备用探测 `192.168.63.9`）。
3. 控制面：HTTP CGI（明文）。
4. 实时预览：RTSP（路径见下）。
5. 文件浏览/下载：HTTP，`/link/` 前缀。

## 网关与基址

| 用途 | 值 |
|------|-----|
| 主网关 | `http://192.168.100.1` |
| 备用网关 | `http://192.168.63.9`（部分 `cgi-bin` 出现） |
| 文件根 | `http://192.168.100.1/link/` |
| param 入口 | `http://192.168.100.1/param.cgi?` 或 `/cgi-bin/param.cgi?` |

客户端探测顺序：先 `192.168.100.1`，失败再试 `192.168.63.9`。

## 实时流（RTSP）

| Path | 说明 |
|------|------|
| `/cam1/h264` | 主码流 H.264（优先） |
| `/cam1/h264-1` | 辅码流 H.264 |
| `/cam1/mpeg4` | MPEG4 主 |
| `/cam1/mpeg4-1` | MPEG4 辅 |

完整 URL 示例：`rtsp://192.168.100.1/cam1/h264`

原生播放侧：`com.demo.sdk.Player` + `libdemo.sdk.so`（内嵌 RTSP/FFmpeg）。  
iOS 若系统 `AVPlayer` 无法播 RTSP，实时预览改用可播 HTTP 回退或第三方 RTSP 播放器；列表回放优先 HTTP 文件/`video_player`。

## HTTP CGI

### param.cgi

| 请求 | 用途（推断） |
|------|----------------|
| `/param.cgi?action=list&group=login` | 查询登录/设备状态 |
| `/param.cgi?action=update&group=login&username=admin&password=` | 设置/校验登录（默认用户 `admin`） |
| `/param.cgi?action=update&group=login&username=` | 更新登录用户名 |
| `/param.cgi?action=update&group=wifi&dhcp=0&network_type=1&ssid=` | 配置设备 Wi‑Fi AP SSID |
| `/param.cgi?action=update&group=wifi&sta_ssid=` | STA 模式 SSID |
| `/param.cgi?action=update&group=xgpush&xg_devname=` | 推送设备名 |
| `/param.cgi?action=remove&group=userlogin&username=...` | 移除用户登录 |
| `/cgi-bin/param.cgi?action=writeDate&Date=` | 校时 |

### server.command

| 请求 | 用途（推断） |
|------|----------------|
| `/server.command?command=get_online` | 是否在线 |
| `/server.command?command=get_wifilist` | Wi‑Fi 列表 |
| `/server.command?command=reload_config` | 重载配置 |
| `/server.command?command=set_resol&type=h264&pipe=` | 设置分辨率 |
| `/server.command?command=start_record_pipe&type=h264&pipe=` | 开始录像管 |
| `/server.command?command=stop_record&type=h264&pipe=` | 停止录像 |
| `/server.command?command=is_pipe_record&type=h264&pipe=` | 是否正在录 |

响应格式（公开 Avadesign/Lx520 惯例，待真机确认）：多为 JSON，如 `{"value":"1"}`。

### SkyEye

| 请求 | 用途（推断） |
|------|----------------|
| `/SkyEye/ctrlServerConfig.ncgi?doAction=write&Date=` | 服务端校时 |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=read&ActItem=SCHEDULE` | 读报警计划 |
| `/SkyEye/ctrlAlarmInConfig.ncgi?doAction=write&btnType=Apply&ActItem=SCHEDULE&SCH0_Enable=` | 写报警计划 |

## 文件列表与下载

- 基址：`http://192.168.100.1/link/`
- Android 侧类：`LoggerSDCardFoldersActivity` / `LoggerSDCardFilesActivity` / `LoggerDownloadManager`
- Bean：`LoggerRemoteFolderResult` / `LoggerRemoteFileResult` / `LoggerRemotePhotosResult`
- 字段线索：`folderName`、`folderIndex`、`downloadUrl`、`getRemoteFileTime`

列表 HTML/JSON 具体结构 **待真机采样**。客户端实现策略：

1. `GET {base}/link/` 解析目录条目（链接 / 文件名）。
2. 进入子路径继续 `GET`。
3. 文件直接 HTTP GET 下载到 App Documents。
4. 日期归档：优先从文件名解析 `YYYYMMDD` / `YYYY-MM-DD`，否则用远端时间或本地下载时间。

常见行车视频文件名模式（多机型惯例，需校准）：`YYYYMMDD_HHMMSS_*.mp4` 或含 `FRONT`/`REAR`/`EVENT`。

## 默认凭据

| 项 | 值 |
|----|-----|
| 热点密码提示 | `88888888` |
| CGI 用户 | `admin` |
| CGI 密码 | 可能为空或同热点密码（待确认） |

## SDK 线索

- Java：`com.demo.sdk.Lx520` / `Controller` / `Player` / `Scanner` / `EasyConfig` / `DisplayView`
- Native：`libdemo.sdk.so`（RTSP Client、H264、录像）
- 播放：ijkplayer / GSYVideoPlayer（Android）

## iOS 客户端探测流程（本项目）

```
1. 用户保存 SSID + 密码
2. 打开系统设置，手动加入热点
   （个人开发者账号不支持 Hotspot Configuration / Access Wi‑Fi Information entitlement，
    无法由 App 自动加网；付费 Team 若开通对应能力可再改回 NEHotspotConfiguration）
3. GET http://192.168.100.1/server.command?command=get_online
   失败则试 192.168.63.9
4. 实时：rtsp://{host}/cam1/h264（失败可试 h264-1）
5. 列表：GET http://{host}/link/ …
6. 下载：HTTP GET 文件 URL → 本地 Documents/videos
```

## 上车校准清单

- [ ] 确认网关 IP
- [ ] 确认 `get_online` / `param.cgi` 响应体
- [ ] 确认 RTSP 可播 path
- [ ] 保存一份 `/link/` 原始响应到 `docs/captured/`
- [ ] 确认文件名日期规则与下载直链
