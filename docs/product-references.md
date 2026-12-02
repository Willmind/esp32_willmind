# 行迹圆屏 · 产品与技术参考资料

归档于 2026-12-03，供开发和设计共同查阅。当前样机是微雪 1.75C（466 × 466）和 iPhone 16 Pro Max。我们正在验证的使用场景是骑手在手机上选好路线，锁屏放进口袋，仍能从车把圆屏看到下一次转向和剩余距离。

## 四份原始资料

| 资料 | 内容摘要 | 在行迹圆屏里怎么用 |
| --- | --- | --- |
| [摩托车圆屏导航 · 产品概念分支图](https://4mn3hde58eryw.doubao.link/app/app_17k6xdamb42) | 从通用开发板出发，靠原创主题、包装和上手体验做出差异。首批提出「雷达猎手」「罪恶霓虹」，¥449 是概念稿中的定价假设。 | 设计师先画同一个路口的巡航、转向、断连三个状态，在 1.75C 上检查箭头、字号和对比度。两人可以用同一条模拟路线比较主题的可读性。 |
| [拍档开发工作流 · 软件线 V1.0](https://4mn3hde58eryw.doubao.link/app/app_17k6xg31ans) | 手机负责算路，设备负责绘制。先做本地雷达表盘和 BLE 转向消息，后续再加沿途地图缓存、主题切换和功耗测试。原稿从 Android / Flutter 起步。 | 本项目已选 iPhone 首发，用 SwiftUI 和 Core Bluetooth 连接 ESP-IDF、NimBLE、LVGL 固件。沿用原稿“每阶段在圆屏上验收”的做法。 |
| [Koo0527/New-MotoNav 源码仓库](https://github.com/Koo0527/New-MotoNav) | 可查 iOS、Android、固件和各自的验证记录。iOS 源码有驾车、骑行与网页摩托路线等不同路径。 | 用具体源码确认导航引擎在哪一步产生数据、何时进入后台、断连后该恢复哪条提示。原创 App 通过自己的 BLE 协议实现这些行为。 |
| [MotoNav 产品官网](https://motonav.asia/) | 面向自备硬件的用户展示软件、实机视频、网页刷写、安装配置、购买下载和订单找回流程。首页的交互模拟和桌面实拍在页面上分别标注。 | 开发看锁屏与补图的说明。设计看实拍中转向和距离的主次。交付时参考买家从确认板型、安装 App、蓝牙连接到第一次导航的操作顺序。 |

## 接真实导航时，读哪几处

- **转向和距离从哪里来。** 在归档版本的驾车路径里，`NaviBridge.swift` 启动 GPS 导航，处理高德回调，把转向和当前路段剩余距离送往圆屏。自行车另有 `RideBridge.swift`，摩托车网页路线另有 `WebMotor.swift`。评估摩托车产品时，需单独确认所选导航服务的车型、试用权限和对外接屏的授权范围。[驾车回调](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/ios/MotoNav/NaviBridge.swift#L1158) · [网页摩托路线](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/ios/MotoNav/WebMotor.swift) · [高德摩托车算路说明](https://lbs.amap.com/api/ios-navi-sdk/guide/route-plan/motorcycle-route-plan)
- **手机锁屏后，哪些数据还能更新。** 源码声明了后台定位和蓝牙模式，并在导航期间启用后台位置更新。商业官网 FAQ 说明沿途已准备好的地图可以继续显示，偏离覆盖区域时可能要回到 App 补图。行迹首轮只测转向和距离，这让我们可以在加入地图下载前单独验证后台链路。[iOS 后台声明](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/ios/MotoNav/Info.plist#L46) · [导航期间的定位设置](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/ios/MotoNav/NaviBridge.swift#L215) · [官网工作原理与 FAQ](https://motonav.asia/#architecture)
- **商业产品如何使用这些资料。** 固定版本的 New-MotoNav 许可允许个人非商业学习、修改和自用。将其代码或修改版预装到设备销售，须事先取得相关权利人的书面许可。官网有付费下载入口，两处资料之间的授权关系无法从该入口确认。行迹的界面、图标、业务代码和通信协议独立维护。[固定版本许可](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/LICENSE.md) · [iOS 界面来源说明](https://github.com/Koo0527/New-MotoNav/blob/d83f935ac40aa75e4c446d1ff7f3bfca73cdaed8/ios/UI-SOURCE-NOTICE.md) · [官网购买入口](https://motonav.asia/buy/)

## 我们自己的验收进度

| 场景 | 截至归档日的结果 |
| --- | --- |
| iPhone 前台回放模拟导航 | 已通过。Build 2 发出七帧，实物显示直行、左转、右转和到达，已目视确认终点文案。 |
| 圆屏中途重启 | 已通过。左转 60 米处重启后自动重连，圆屏重新收到当前提示并继续到达。 |
| iPhone 锁屏放口袋，位置持续变化 | 待测。先用实际定位更新到固定测试点的距离，脱离调试器验证。 |
| 真实摩托路线经过路口、偏航重算 | 待测。接入导航服务后，验证过路口能切到下一步，偏航时能清除旧箭头，蓝牙恢复后能显示当前位置的提示。 |

行迹的复现步骤与硬件验收记录见 [项目 README](../README.md)。早期 1.75C 移植使用的 New-MotoNav 参考版本另存于[个人实验仓库的固定归档](https://github.com/Willmind/esp32/tree/a7f6448aa1463338fa4095785629a43953d7b42d/references/new-motonav)。
