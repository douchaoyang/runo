## 主机

| 用途                      | 地址                                      |
| ------------------------- | ----------------------------------------- |
| 列表 / 校时（SK cgi-bin） | `http://192.168.100.1/cgi-bin/param.cgi?` |
| 热点网关                  | `192.168.100.1`                           |

## SK 业务 URL（`192.168.100.1`）

- 判型：`…?action=test`
- 目录：`…?action=list&group=videodir&fmt=link&pipe=0&type=0`
- 文件：`…&group=file&…&folder=…`
- 校时：`…?action=writeDate&Date=yyyyMMdd&Hour=&Minute=&Second=&SetNow=0&TimeZone=GMT-0800`
- 直链：`http://192.168.100.1/link/` + folder（去前导 `/`）+ `/` + filename
- RTSP：`rtsp://192.168.100.1:554/cam1/h264`（App 内不播放，仅提供复制按钮，供 VLC 等外部应用使用；记录仪只允许单路 RTSP）

## App 连接提示

- SSID：`Runo-HIXXXXXX`
- 密码：`88888888`

## 说明

应用内设置仅暴露「同步设备时间」，不再提供实时预览。格式化 SD / 取版本等 CGI 仍可能存在于固件，但 App 不再调用。
