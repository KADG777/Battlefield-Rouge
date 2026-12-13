# 怠惰第二关 · 配重长庭

正式场景 `maps/realms/sloth_2.tscn` 从 40 × 48 米扩至 64 × 100 米。出生点在 z = 43，门在 z = −44。两道拱门与金色地面刻线对应波次边界。走高廊、中央栈道或低侧路都能越线。两侧高廊分别高 2.25 米、1.25 米，两端坡比 1:4。

| 战区 | 触发 | 深度 1 / 2 / 3 / 4 |
| --- | --- | --- |
| 日晷前庭 | 入场 | 4 / 5 / 5 / 6 |
| 配重中庭 | z < 17 | 4 / 4 / 4 / 5 |
| 钟下后庭 | z < −16 | 5 / 5 / 6 / 6 |

沿用第一波一位蓄能法师，后两波按距离、视线和占位挑选出生点。深度 4 原有三名基础精英均分到三波。未清完上一波即可推进，折返不重刷。提前清空会显示前进提示，全部敌人击败后才发放奖励。战役复用本图的第四战斗房同样生效，精英试炼仍走独立双波规则。

## 实机

[扩建前入口](../sloth-meridian/after/room-2-entry.jpg) · [扩建后入口](room-2-entry.jpg) · [西侧高廊](room-2-west.jpg) · [中庭](room-2-court.jpg) · [钟下后庭](room-2-rear.jpg)

![配重长庭俯瞰](room-2-overview.jpg)

Godot 4.7.2，Forward+，1280 × 720。截图固定敌人位置，沿途保留尚未击倒的敌人。俯视图使用单独相机隐藏 HUD。复拍命令如下。

```sh
godot --headless --import
godot --resolution 1280x720 --fixed-fps 60 res://tests/sloth_meridian_proof.tscn -- --out=user://long-court
```

## 验证记录

运行 `python tools/gen_realms.py` 与 `python tools/gen_zones.py` 后只有 sloth_2 地图变化。用 `godot --headless res://tests/<名称>_test.tscn` 运行以下场景。

| 名称 | 通过 | 核对内容 |
| --- | ---: | --- |
| realm_wave_encounter | 96 | 四档人数，出生点地面和导航，双高廊实走，越线、折返、残敌与天赋球 |
| sloth_sanctum_combat | 102 | 清除援兵对独立技能测试的干扰，检查配重遮挡、栈道和锚定者绕行 |
| campaign_realms | 262 | 正式战役推进与奖励交接 |
| realm_stage | 27 | 继承状态及待刷数量 |
| difficulty_curve_phase_a / phase_b | 91 / 155 | 楼层难度与波次 |
| m2_multi_door_flow | 41 | 多门选择与交接 |
| sloth_colossus | 55 | 怠惰 Boss 回归 |

截图退出时仍有原有的 7 个 Texture RID 警告。未计时验证低配设备帧率，未人工打完最高难度的三波叠加。
