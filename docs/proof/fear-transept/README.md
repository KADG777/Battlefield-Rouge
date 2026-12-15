# 恐惧第二关 · 管风琴高厅与沉月回廊

2026-12-15 · #434 · 正式地图 `res://maps/realms/fear_2.tscn`。从出生点面向后殿，向左沿前庭最外侧的平桥上行可进入管风琴高厅，向右在悬钟后的横廊转入下坡可进入沉月回廊。两侧斜坡净宽按地面宽度 4.8 米设计，外侧没有护栏。原中路断桥和两座内桥仍可通行。

## 同机位对照

| 视角 | 245493f | 扩建后 |
| --- | --- | --- |
| 西侧内桥望向管风琴 | ![原西墙](before/organ.jpg) | ![高厅](after/organ.jpg) |
| 东侧内桥望向月轮 | ![原东墙](before/moon.jpg) | ![低廊](after/moon.jpg) |
| 由前庭看向西坡 | ![西侧原状](before/northwest.jpg) | ![西坡入口](after/northwest.jpg) |
| 从后场回望东坡 | ![东侧原状](before/southeast.jpg) | ![东坡出口](after/southeast.jpg) |

[管风琴近景](after/pipes.jpg) · [月轮近景](after/crypt.jpg)

Godot 4.7.2 stable，Forward+，RTX 4060 Laptop，1280 × 720。使用正式玩家相机，固定敌人动作并依次设定机位，直接导出游戏画面。基线仅加拍摄机位。近景在拍完后场之后回到两处新平台拍摄，HUD 会保留第三波进度。没有对画面做后期处理。

## 复现与实走

```sh
godot --headless --import
godot --resolution 1280x720 --fixed-fps 60 res://tests/fear_sanctum_test.tscn -- --out=user://fear-transept
godot --headless res://tests/fear_hound_navigation_test.tscn
godot --headless res://tests/realm_wave_encounter_test.tscn
godot --headless res://tests/fear_playtest_test.tscn
```

- 使用自动输入控制正式玩家从西侧 z = 38 走至 −17.50、从东侧 z = 21.8 走至 −31.51。两条路线分别实测经过 +3.2 米和 −2.2 米平台，四段斜坡均不需要跳跃。两翼中心掩体可挡住水平射线。
- 在 34 个候选落点检查地面、碰撞净空与返回出生点的导航路径。猎犬能追上高厅并能从低廊追到后场。战斗测试分别从东西越线，验证第二波出现在所选外厅、切换路线不重刷、前两波有存活敌人仍能触发第三波。
- 另行验证原断口跳跃、翻板坠落扣 30 点、清场后领奖、角色步行抵达门扉并交互换房。测试脚本控制击杀和交互，未人工通关最高难度。两个地图生成器重跑无新增差异。

## 本地测试摘要

原生截图测试共 131 项通过，包含导出检查。原版和扩建版均在原生渲染进程退出时提示 7 个 Texture RID 未释放。未测试低配显卡帧时间。

以下为 18 个独立存档的无界面场景日志摘要，共 1,386 项通过。与原生测试有重叠，未重复计数。

```text
fear_sanctum_test  FEAR SANCTUM: 116 checks, 0 failed
fear_hound_navigation_test  FEAR HOUND NAVIGATION: 30 checks, 0 failed
realm_wave_encounter_test  REALM WAVE ENCOUNTER: 126 checks, 0 failed
fear_playtest_test  FEAR PLAYTEST: ALL PASSED (55 checks, 0 failures)
global_enemy_nav_targeting_v2_test  GLOBAL ENEMY NAV & TARGETING V2: 46 checks, 0 failed
fear_realm_test  FEAR REALM: ALL PASSED (36 checks, 0 failures)
fear_morph_crawler_test  FEAR MORPH CRAWLER: 20 checks, 0 failed
realm_void_test  REALM VOID: 24 checks, 0 failed
campaign_realms_test  ALL PASSED (262 checks)
difficulty_curve_phase_a_test  DIFFICULTY CURVE PHASE A: ALL PASSED (93 checks, 0 failed)
difficulty_curve_phase_b_test  DIFFICULTY CURVE PHASE B: ALL PASSED (161 checks, 0 failed)
mind_resonance_test  MIND RESONANCE TEST: ALL PASSED (53 checks)
talent_orb_ingame_test  ALL PASSED (118 checks, 0 failed)
realm_stage_test  REALM STAGE: 27 checks, 0 failed
run_director_test  ALL PASSED (125 checks)
fear_reaper_test  FEAR REAPER: 27 checks, 0 failed
fear_oculus_test  FEAR OCULUS: ALL PASSED (40 checks, 0 failures)
fear_hitches_test  FEAR HITCHES: 27 checks, 0 failed
```
