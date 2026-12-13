# 悲伤 · 雨后水庭与回廊

两关沿用原有战役地图。第一关由门扉上方的送别钟和廊间漂灯引导视线。第二关由花窗标记出口方向，坡边线与菱形嵌纹沿环廊延伸。花瓣和灯盏跟随水位，剥夺后隐藏。静态雕饰和漂浮物各合成一张网格，均无碰撞。

## 原生对照

Godot 4.7.2，Windows Forward+，1280×720，固定 60 FPS。两次运行均使用 `tests/sorrow_court_proof.tscn -- --visual-only --out=输出目录`，直接保留原生 JPEG。改前版本为上游 `0138786`。实机战斗、雨线和漩涡位置可能存在差异。

| 机位 | 改前 | 改后 |
| --- | --- | --- |
| 送别水庭入口 | [原图](before/room-1-entry.jpg) | [本版](after/room-1-entry.jpg) |
| 守候石像 | [原图](before/room-1-votives.jpg) | [本版](after/room-1-votives.jpg) |
| 沉没回廊入口 | [原图](before/room-2-entry.jpg) | [本版](after/room-2-entry.jpg) |
| 弧形步道 | [原图](before/room-2-crescent.jpg) | [本版](after/room-2-crescent.jpg) |
| 刻纹掩体 | [原图](before/room-2-cover.jpg) | [本版](after/room-2-cover.jpg) |
| 浅水捷径 | [原图](before/room-2-flooded-cut.jpg) | [本版](after/room-2-flooded-cut.jpg) |
| 回廊灯火 | [原图](before/room-2-votive-lights.jpg) | [本版](after/room-2-votive-lights.jpg) |

## 验证

| 场景 | 结果 |
| --- | --- |
| `sorrow_court_proof` 原生，含交互和截图 | 83/83 |
| `sorrow_arch_exp_test` | 38/38 |
| `sorrow_water_test` | 33/33 |
| `sorrow_realm_test` | 22/22 |
| `sorrow_whale_basin_test` | 13/13 |
| `realm_stage_test` | 27/27 |

原生自动化走过两关，验证掩体截断射线、绕行、漩涡恢复、剥夺、领卡和按 F 过门。清场停顿结束后才生成天赋球，脚本改为等待奖励出现，最多一秒。战斗逻辑未改动。退出时仍有七个既有 Texture RID 残留警告。固定帧步长不代表实测帧率，尚未在低配设备上长时间运行。
