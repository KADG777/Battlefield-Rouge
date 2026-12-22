# 恐惧 Boss 房 · 蚀月审判庭

在正式 `maps/realms/fear_boss.tscn` 里，玩家先看见审判之瞳，穿过翻板或侧桥，击败它后沿两尊蒙眼石像之间的长阶走向出口。藏在厅顶的吊冠与桥下的深井上下相对。桥下两只幽灵仅作景观，不受击，也不攻击。

## 同机位实机对比

| 机位 | 改造前 · 22f7221 | 改造后 |
| --- | --- | --- |
| 入口第一人称 | ![旧入口](before/01-entry.jpg) | ![新入口及吊冠](after/01-entry.jpg) |
| 左侧桥 | ![旧侧翼](before/03-flank.jpg) | ![石像、旁听席和月蚀窗](after/03-flank.jpg) |
| 俯看桥下 | ![旧桥下](before/04-abyss.jpg) | ![深井与锁链](after/04-abyss.jpg) |

## 战斗与清场

| 战斗、预警 | 清场与出口 |
| --- | --- |
| ![月蚀覆盖玫瑰窗](after/02-tribunal.jpg) | ![满月与碎片](after/09-release.jpg) |
| ![侧路观察扫射](after/08-beam.jpg) | ![中央长阶及门扉近景，战斗中](after/07-stair.jpg) |

[仰望悬冠](after/05-crown.jpg) · [原生截图记录和测试日志摘录](checks.txt)

`FearRealm` 仅在 `boss_arena` 为真时加载独立内殿。沿用原有外墙、顶棚、桥面和楼梯碰撞，五个瞬移点、三块翻板、掉落扣 30 血及复位规则不变。月轮随恐惧剥夺在 1.8 秒游戏时间内显露，暂停时冻结，恢复恐惧后逆向退回。月蚀动画不控制奖励和出口。

## 复现

在项目根目录用 Godot 4.7.2 运行。实机截图使用 Vulkan Forward+、1280 × 720，默认输出目录为 `user://fear-tribunal`。

```sh
godot --path "." --resolution 1280x720 --fixed-fps 60 --audio-driver Dummy res://tests/fear_tribunal_proof.tscn
godot --path "." --headless res://tests/fear_sanctum_test.tscn
godot --path "." --headless res://tests/fear_oculus_test.tscn
godot --path "." --headless res://tests/fear_playtest_test.tscn
```

截图场景冻结玩家和 Boss 的自主移动，保留系统鼠标，先拍原生玩家视角，再切换固定相机。第八张由真实扫射技能触发，第九张由脚本施加致命伤后采集，同时检查胜利、碎片和满月。旧版在添加死亡检查之前采集前八个机位。表现验收不等同于手动打通战役。

## 开销和限制

石构、装饰和桥面分组合批。入口画面的绘制调用由 608 增至 632，图元由 86592 增至 184064。这是特定截图帧的渲染计数，未测低配设备持续战斗帧率。改造前后均有导航体素取整警告和原生截图退出时的 7 个纹理 RID 警告。
