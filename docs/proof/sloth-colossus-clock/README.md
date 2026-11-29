# 沉眠巨像 · 黄晶胸钟

Godot 4.7.2 Windows Forward+。运行 `tests/sloth_colossus_proof.tscn` 加载正式怠惰 Boss 房 `maps/realms/sloth_boss.tscn`，用同一机位拍摄战斗姿态。

| 原生画面 | 表现 |
| --- | --- |
| [半跪沉睡](01-sleeping.jpg) | 石身一手撑地，肩、前臂和膝盖覆有黄晶甲。胸钟可见旧金刻度、停在最后一格的指针和下方摆锤。 |
| [琥珀休眠](02-hibernation.jpg) | 四片黄晶盖甲合住钟面，中央接缝亮起。 |
| [二阶段醒来](03-awakened.jpg) | 半血后抬头和肩部，眼缝亮起，摆锤高高扬起预备震波。 |
| [胸钟射线](04-clock-ray.jpg) | 射线从表盘轴心发出。 |

## 验证

- [Boss 专项](colossus.log) 55 项通过，覆盖前臂命中、摆锤前摇、暂停、休眠合甲、破壳张开、二阶段和钟芯射线的实际起点、遮挡与命中。
- [战役流程](campaign.log) 177 项通过。怠惰敌人 25 项、悬钟庭院 74 项回归通过。
- [原生截图日志](native.log) 记录四个姿态的实际状态。窗口退出时记录 7 个纹理 RID 警告。
