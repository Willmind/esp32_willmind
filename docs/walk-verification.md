# 步行折返验证记录

行迹圆屏 0.2.0（Build 3）用 Core Location 记录本次步行去程。返程在 iPhone 上把位置匹配到反向轨迹，沿轨迹计算距下一个折角的距离，通过现有 BLE 特征发送。圆屏显示记录、转向、偏离、定位等待和到达状态。此流程独立实现，未引入参考项目的源码、素材或地图服务。

## 判定条件

- App 在前台由用户开始行程，声明后台定位和 BLE central 模式。系统授予使用期间的精确位置后开始连续定位，停止行程或到达时关闭定位。[Apple 后台位置更新](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates)
- 超过 10 秒的旧位置、顺序颠倒的点和水平精度超过 20 米的点不会推进路线。转向根据简化后的轨迹计算，沿路线过弯后切到下一步。连接恢复时发送当前状态。过期的转向会切换成等待定位。
- 在真机上测锁屏时，启动 App 后脱离 Xcode 调试器，先确认圆屏已显示 GPS 提示，再用侧键锁屏。记录锁屏状态和圆屏收到更新的时间。原地录点能验证后台回调，转向距离与偏离恢复需要移动验证。

## 可重复的检查

仓库根目录可运行以下命令检查转向方向、沿路距离、偏航后的恢复、闭环路线的起点，以及两代 BLE 编码。

```sh
xcrun swiftc ios/RideDial/Cue.swift ios/RideDial/ReturnTrail.swift ios/tests/ReturnTrailChecks.swift -o /tmp/ride-trail-checks
/tmp/ride-trail-checks
```

`WalkUITests` 在模拟器使用系统测试定位，操作同一套「记录去程」「原路返回」入口。指定测试模拟器事先安装 App，并用 `xcrun simctl privacy <模拟器ID> grant location com.willmind.ridedial.demo` 开启使用期间定位。

## 本次验证 · 2026-12-03

圆屏应用镜像已通过构建和设备写入校验，启动日志确认了显示、触摸和 BLE 广播。更新前，已比对 app0 和 0.1.0 回退镜像、以及板上分区表。iOS 0.2.0 Build 3 已编译、签名并安装到 iPhone 16 Pro Max。

| 验收项 | 结果 |
| --- | --- |
| 算法与协议 | 主机回归通过。覆盖向左转、向右转、距离递减、偏离后回到路线、起终点重合时避免提前到达，以及 v1/v2 数据包。 |
| App 前台 | iOS 模拟器的系统定位回放通过。通过界面记录 L 形路线、开始返程、识别左转、返回起点并停止定位。 |
| App 后台 | iOS 模拟器测试通过。返程开始后回到主屏幕，继续注入位置直到到达起点。移至远离路线处并等待 11 秒让旧位置过期，再打开 App，界面仍显示已回到起点。 |
| 两台实物 | iPhone 16 Pro Max 与 1.75C 连接成功。01:19（北京时间）在手机解锁期间，圆屏串口收到 GPS LOCATING、GPS RECORD，已验证真实定位到圆屏的传输。起点处记录距离为 0 米。锁屏后连续更新、户外沿路距离和经过转弯待验收。 |

实刷应用镜像 SHA-256 为 `d6a4070d20bb925610100b457ab6cf4b1ed98cf4297aac20e3fd4546df6c7f94`。
