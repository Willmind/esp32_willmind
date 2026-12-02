# 行迹圆屏

面向微雪 ESP32-S3-Touch-AMOLED-1.75C 的原创骑行导航演示。iPhone 在前台回放一段模拟路线，通过 BLE 发送转向、距离和路口序号。圆屏本地绘制 466 × 466 的雷达风格界面。演示可离线运行，无需定位权限或地图 Key。

## 真机体验

1. 给 1.75C 供电，在 iPhone 上打开「行迹圆屏」并允许蓝牙。App 自动寻找广播专用服务的圆屏。圆屏待机时显示「等待手机连接」。
2. 手机显示「已连接圆屏」后点「开始演示」。圆屏先显示直行 180 米，然后是直行 80 米、左转 60 米、左转 20 米、右转 100 米、右转 30 米，最后显示「已到达」。每帧间隔约 3 秒。
3. 点「停止演示」可回到待机，到达后可点「重新演示」。演示途中断开连接时，圆屏清除旧转向，App 暂停回放。在 App 前台恢复连接后，手机重新发送当前帧并继续播放。若连接仍在但超过 10 秒收不到行进帧，圆屏显示「等待更新」。

## 编译

固件使用 ESP-IDF v5.5.5、NimBLE、LVGL 9.5 和微雪 1.75C BSP 3.0。依赖版本在 `firmware/dependencies.lock` 中。安装 ESP-IDF 并启用其终端环境后，在仓库根目录运行以下命令。

```sh
idf.py -C firmware build
```

该工程的 32 MB 分区表与本次样机一致。已有固件的设备先备份，再核对板上分区表以及当前 OTA 启动槽。本次样机使用 app0，构建所得应用为 `firmware/build/ride_dial.bin`。在分区表与启动槽核对一致的同一台设备上，可用以下命令更新当前应用。

```sh
idf.py -C firmware -p /dev/cu.YOUR_PORT app-flash
```

手机端用 Xcode 打开 `ios/RideDial.xcodeproj`，在 Signing & Capabilities 选择自己的 Team，选中 iPhone 后运行。默认 Bundle ID 为 `com.willmind.ridedial.demo`，可按签名团队调整。项目生成配置保存在 `ios/project.yml`。

## 数据协议 v1

iPhone 作为 BLE central，寻找服务 `6D229152-45F3-4B2B-A23D-3CD7FE117C10`。圆屏作为 peripheral，在相同 UUID 前缀、结尾为 `7C11` 的特征上接收带响应写入。一帧固定 6 字节。

| 字节 | 含义 |
| --- | --- |
| 0 | 版本，固定为 1 |
| 1 | 0 待机，1 直行，2 左转，3 右转，4 到达 |
| 2–3 | 剩余距离，单位米，UInt16 小端 |
| 4–5 | 当前路口序号和总数，各 1 字节，待机时均为 0 |

例如 `01 02 3C 00 02 04` 表示 4 个阶段中的第 2 个，前方 60 米左转。显示端独立处理连接状态和数据超时。手机端收到本次写入响应后，才安排下一个模拟事件。

## 代码与素材

- `ios/RideDial/` 包含 SwiftUI 界面、模拟路线和 Core Bluetooth 通信。
- `firmware/main/` 包含圆屏状态显示、箭头几何和 GATT 服务。
- 中文字形由 LVGL 分发的 Source Han Sans SC 裁剪生成，字形生成参数见 `firmware/fonts/dial_han.c` 文件头，授权随附于 `firmware/fonts/OFL.txt`。第三方组件保留各自许可。[微雪板级支持](https://github.com/waveshareteam/ESP32-S3-Touch-AMOLED-1.75C) · [LVGL](https://github.com/lvgl/lvgl)

下一阶段可将模拟路线替换为真实导航事件，再验证 iPhone 锁屏期间的位置更新、圆屏提示时机和偏航重算。首版的验收场景为前台模拟回放。
