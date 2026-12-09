# 悬晶浑仪裂门（Obsidian Astrolabe Portal）正式落地验证

本目录记录 `feat/portal-obsidian-astrolabe` 在 Windows Godot 4.7.2 Forward+ `AgX` 下的正式生产场景实机截图，由 `tests/obsidian_astrolabe_portal_proof.tscn` 采集。

## 实机画面

- 战斗房三分支悬晶浑仪出口门（开启态）：`01_combat_3doors_unlocked.png`
- 战斗房中门选中 + 两侧虹膜封锁 + 前景水平裂隙门同框：`02_combat_door_selected_and_rift.png`
- `StasisHub` 静滞之门出发门（持械解锁态）：`03_stasis_hub_departure_gate.png`

## 复现命令

```bash
godot --path . --resolution 1920x1080 --windowed res://tests/obsidian_astrolabe_portal_proof.tscn
godot --headless --path . res://tests/obsidian_astrolabe_portal_test.tscn
```
