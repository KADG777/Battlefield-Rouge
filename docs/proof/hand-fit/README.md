# 五套手型的原生画面对照

2026-12-16 · [#456](https://github.com/kyrie21z/Battlefield-Rouge/issues/456) · Godot 4.7.2 Forward+ · Blender 4.5.3

`tests/hand_fit_proof.tscn` 在固定光照下实例化正式玩家，通过 `equip_weapon` 切换模型。每张图由 Godot 视口的六帧组成。改前在 `25777d8` 拍摄，改后基于 `4d0a4fa`。前后三个常规视角依次为玩家视角和左右侧面。后三个特写按新手型重新取景。俯仰图从上到下是 −55°、−45°、+45°，动态图依次为副姿态、回弹、重组进度 50%。

| 模型 | 原版 | 调整后 | 俯仰 | 动作 | 每只手最近顶点的距离范围 |
| --- | --- | --- | --- | --- | --- |
| 步枪 | [原版](before/rifle.jpg) | [近景](after/rifle.jpg) | [俯仰](after/rifle_pitch.jpg) | [动作](after/rifle_motion.jpg) | 1.18–1.44 mm |
| 霰弹枪 | [原版](before/shotgun.jpg) | [近景](after/shotgun.jpg) | [俯仰](after/shotgun_pitch.jpg) | [动作](after/shotgun_motion.jpg) | 0.37–1.18 mm |
| 加特林 | [原版](before/gatling.jpg) | [近景](after/gatling.jpg) | [俯仰](after/gatling_pitch.jpg) | [动作](after/gatling_motion.jpg) | 0.38–0.98 mm |
| 激光枪 | [原版](before/laser.jpg) | [近景](after/laser.jpg) | [俯仰](after/laser_pitch.jpg) | [动作](after/laser_motion.jpg) | 0.37–1.18 mm |
| 黑晶手枪 | [原版](before/obsidian_pistol.jpg) | [近景](after/obsidian_pistol.jpg) | [俯仰](after/obsidian_pistol_pitch.jpg) | [动作](after/obsidian_pistol_motion.jpg) | 0.71–2.55 mm |

## 检查范围

- 在 −80° 到 +80° 逐度取样，另取副姿态、回弹、重组 12%、24%、36%、50%、80%、90%、98%。每套 170 个姿态，共 850 个姿态、1,700 份左右手样本。
- 按正式骨架的骨骼变换、绑定权重和选中形态重建双手及前臂。对可见 `Model` 网格双向检测三角形边与面的相交，另要求每只手至少一个顶点在模型表面 3 mm 以内。以上样本均通过。表中是最近顶点到模型的距离，不代表每根手指的距离。
- `weapon_left_grip_test` 在 33 个俯仰角对照两腕定位，检查实体手和碎片在裂痕 3 级、恢复到 0 级及换回手枪后的形态。详细命令见[复测说明](../../../tools/protagonist_hands/README.md)。
- 几何检查不覆盖共面重叠、双手之间的自相交、上臂、粒子、近战切换的混合帧或多个动作同时发生的所有组合。未人工通关。

## 本地回归

Godot 无界面运行以下测试场景，文件均为 `tests/<名称>_test.tscn`。

```text
PASS  protagonist_body
PASS  weapon_left_grip
PASS  weapon_reassembly_views
PASS  obsidian_pistol
PASS  gatling_rifle_fix
PASS  gatling_spinup_secondary
PASS  weapons_arsenal
PASS  body_awareness
PASS  body_reassembly
PASS  fear_decoy_snapshot
PASS  weapons
PASS  melee
PASS  gun_feel
PASS  obsidian_pistol_feel
PASS  m5_weapon_aspects
PASS  stasis_hub
PASS  run_director
PASS  mind_blade_feel
PASS  m3_ballistic_hammers
PASS  m3_energy_hammers
PASS  hub_armory_pickup
PASS  weapon_armory
PASS  mind_blade
```

`m5_weapon_aspects` 的 101 项断言通过。无界面下输出 3 条 `Parameter "material" is null`，未修改的本地主线工作区 `7c7f4af` 也复现相同输出。部分重复运行在退出时有 ObjectDB 清理警告。
