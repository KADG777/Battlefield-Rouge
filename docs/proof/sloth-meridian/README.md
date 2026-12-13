# 怠惰普通关 · 日晷与悬沙

以 `9096249` 为基线，使用同一拍摄脚本加载战役的 `sloth_1` 和 `sloth_2`。保留玩家视角和 HUD，暂停角色移动。以下为 Godot 4.7.2 原生截图，Forward+，1280 × 720。

| 机位 | 改动前 | 改动后 |
| --- | --- | --- |
| 日晷庭入口 | ![原图](before/room-1-entry.jpg) | ![更新](after/room-1-entry.jpg) |
| 侧廊与垂旗 | ![原图](before/room-1-gallery.jpg) | ![更新](after/room-1-gallery.jpg) |
| 日翼钟盘 | ![原图](before/room-1-court.jpg) | ![更新](after/room-1-court.jpg) |
| 配重庭入口 | ![原图](before/room-2-entry.jpg) | ![更新](after/room-2-entry.jpg) |
| 配重庭侧廊 | ![原图](before/room-2-gallery.jpg) | ![更新](after/room-2-gallery.jpg) |
| 配重石与运维栈道 | ![原图](before/room-2-court.jpg) | ![更新](after/room-2-court.jpg) |

## 范围

- 第一关以带翼大钟与地面日晷呼应。第二关用两座悬沙漏、配重侧章和沙漏镶嵌标出配重庭院。两关保留白石和黄铜，增加蓝色珐琅衬盘、柱旗、掩体铭牌与斜坡刻度。
- 将普通关光束移到钟面左侧，体积雾能量由 4.5 调为 2.1，直射能量仍为 12.5。原有驱动齿轮、分针、摆锤和剥夺响应不变。新增装饰合为单个静态网格，不投射阴影，无碰撞。
- 复拍前先导入工程。要复拍基线，在基线副本中仅放入本分支的 `tests/sloth_meridian_proof.gd` 与对应场景。输出路径可替换。

```sh
godot --headless --import
godot --resolution 1280x720 --fixed-fps 60 res://tests/sloth_meridian_proof.tscn -- --out=user://sloth-meridian
```

## 本地验证

使用 `godot --headless res://tests/<名称>_test.tscn` 逐项运行。七个测试场景退出码均为 0。

| 测试 | 结果 |
| --- | --- |
| sloth_sanctum_combat | 102 项通过，覆盖装饰、坡道、导航、钟械动作、剥夺效果和 Boss 隔离 |
| realm_wave_encounter | 90 项通过，含配重庭两波与后场增援 |
| sloth_realm | 25 项通过 |
| sloth_integration | 143 项通过 |
| sloth_colossus | 55 项通过 |
| realm_stage | 27 项通过 |
| monument_optics | 通过 |

截图设备为 RTX 4060 Laptop。前后两次原生截图退出时均有 7 个 Texture RID 残留警告。未做低配硬件帧时间基准或长时间人工通关。
