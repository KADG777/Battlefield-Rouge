# 扇幕广域的弹迹起点 · #490

逐帧图从左至右依次为侧面、第一人称和横移时叠加「双膛齐鸣」的第一人称。三行分别为开火当帧、下一帧及第 4 帧后。横移每帧 0.08 米，截图使用 Godot 4.7.2、Forward+、固定 60 FPS。

| 修复前 · 82ce2d0 | 修复后 · 基于 67510f1 |
| --- | --- |
| ![第二行蓝色晶壳穿过枪身，第三行仍留在原地](before.jpg) | ![第二行弹迹已经离开枪口，横移时不会扫过手臂](after.jpg) |

旧晶壳的两个锥尖各占轴长的 6%。第二帧外壳伸到整条射线长度，后端越过枪口。现在短弹迹共用开火时的枪口位置，首段 0.32 米，最长 2.8 米，沿用普通弹迹的视觉速度。小于 0.5 米的路径和枪口后方的落点不绘制弹迹。散射、伤害与命中时序保持原样。

![怠惰第一关使用扇幕广域和双膛齐鸣](realm.png)

## 复测

```sh
godot --headless --path "." res://tests/m3_ballistic_hammers_test.tscn
godot --path "." --fixed-fps 60 --resolution 1120x630 res://tests/shotgun_fan_proof.tscn
godot --path "." --fixed-fps 60 --resolution 1280x720 res://tests/m3_ballistic_hammers_proof.tscn
```

图集输出至 `user://fan-proof/fan.jpg`，关卡图输出至 `user://m3_ballistic_hammers_proof/m3_2_shotgun_wide_fan.png`。复现旧版需将新增的 `shotgun_fan_proof.gd` 和同名场景放入旧版的 `tests/`。每次开火的竖向散布由游戏生成。

[本地日志摘录](checks.log)包含 14 / 28 条可见弹迹的首尾位置、横移、墙面截断与「冲击重炮」替代晶弹的验证。未做完整战役手动试玩。手枪低弹量声音检查有一次失败，两次独立重跑通过。导航取整、截图退出时的纹理 RID 及握持测试退出时的对象警告仍可见。
