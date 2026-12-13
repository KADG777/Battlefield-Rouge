# 悲伤第二关 · 沉没回廊扩建

战场由 40 × 48 米扩至 72 × 108 米。玩家从 z = 47 出发，门扉在 z = −49.5。沿中轴穿过两道挂灯花窗拱门，走过离水 0.62 米的旧弧廊，或从断口涉水横穿。西侧前廊高 1.6 米，东侧后廊高 2.1 米，两端各有 7 米坡道。浅水区有空座、碑屏与断柱遮挡，出口方向以大花窗为标记。

| 位置 | 增援 | 地形 |
| --- | --- | --- |
| 入场 | 第一波 | 错列空座，西廊入口 |
| z < 9 | 第二波 | 双弧步道、浅水捷径、碑屏 |
| z < −22 | 第三波 | 后殿水道、东廊下坡、守像 |

沿用[四敌波次](../sorrow-vigil/README.md)，深度 1、2 共 12 名，深度 3、4 共 13 名。越线会带着存活的敌人进入下一段，折返不会重复刷怪。雨滴和水面落点共用 45 × 68 网格。漩涡继续每 5 秒生成一个，持续 15 秒，候选点避开实体石构与坡道。

## Godot 原生画面

Windows，Godot 4.7.2，Forward+，1280 × 720。入口保留 HUD 和首波敌人，其余机位隐藏敌人与关卡 HUD。俯视图使用单独的相机。

| [旧版入口](../sorrow-rain-courts/after/room-2-entry.jpg) | 扩建后入口 |
| --- | --- |
| ![旧版入口](../sorrow-rain-courts/after/room-2-entry.jpg) | ![扩建后入口](room-2-entry.jpg) |
| 西侧高廊 | 后殿方向 |
| ![西侧高廊](room-2-west.jpg) | ![后殿方向](room-2-sanctuary.jpg) |

![沉没回廊俯视，入口在下](room-2-plan.jpg)

## 复查

- 用 `tests/sorrow_realm_bench.tscn` 在暂停时按 2 进入正式第二关。
- 用 `--headless --fixed-fps 60 res://tests/sorrow_court_proof.tscn` 检查两关和沉歌鲸场地。脚本分开测试漩涡和路线，走路时暂停随机漩涡并冻结敌人。单独启用一名敌人绕碑寻路，再清场验证领卡和过门。
- 用 `--resolution 1280x720 --fixed-fps 60 res://tests/sorrow_court_proof.tscn -- --only-archive --visual-only --out=输出目录` 复拍。

| Godot 场景 | 通过项 |
| --- | ---: |
| sorrow_court_proof | 114 |
| difficulty_curve_phase_b_test | 159 |
| realm_wave_encounter_test | 116 |
| campaign_realms_test | 262 |
| sorrow_realm_test | 33 |
| sorrow_water_test | 33 |
| sorrow_ambience_test | 13 |
| sorrow_arch_exp_test | 38 |
| sorrow_monolith_test | 62 |
| m2_shop_miniboss_test | 53 |
| talent_orb_ingame_test | 117 |
| 合计 | 1000 |

26 个候选点均通过胶囊碰撞和通往出生区的路径检查。两侧高廊可寻路，玩家能不跳跃上下坡。模拟坠落扣 30 血后返回扩建前庭。重新运行两个地图生成器后工作树无额外变化。

尚未人工完整试玩最高难度或在低配显卡测帧时间。截图进程退出时仍报告已有的 7 个 Texture RID 警告。
