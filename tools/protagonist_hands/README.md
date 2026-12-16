# 主角握姿

`protagonist_hands.blend` 展示黑晶手枪双手握姿和意志短刃的左手握姿。手掌和五指是独立的低多边形体块，左手用 `BladeGrip` 形态键切换。枪柄、短刃和原骨架来自项目已有资产。

`author.py` 保存各指节的截面和定位。`calibration.json` 记录 Godot 实测的手骨与模型之间的变换以及原手骨的蒙皮绑定变换。脚本沿用原骨架，给完整前臂和独立手部生成同名的形态键。黑晶手枪用基础手型，步枪、霰弹枪、加特林和激光枪分别用 `FitRifle`、`FitShotgun`、`FitGatling`、`FitLaser`。

```sh
blender --background --factory-startup --python-exit-code 1 --python tools/protagonist_hands/author.py
```

脚本生成本目录的 Blender 文件和 `assets/models/characters/protagonist_hands.glb`。前臂网格用于正常身体，独立手部网格用于第三、四级裂痕的手部碎片。用 `tests/protagonist_body_proof.tscn` 原生渲染检查腰射、开镜、两侧握柄及挥刃画面。

只更新运行时 GLB 时在 Blender 命令末尾加 `-- --glb-only`。四个场景的定位节点保持纯平移，改动后同步 `tools/blender_crystal_weapons.py`，再导出手型。先用项目指定的 Godot 导入资源，然后从项目根运行以下命令。最后一步需要 NumPy。

```sh
godot --headless --import
godot --headless res://tests/weapon_left_grip_test.tscn
godot --resolution 1120x630 --fixed-fps 60 res://tests/hand_fit_proof.tscn -- --out=user://hand-fit --mesh --fine
python tools/protagonist_hands/check_fit.py "<user 目录>/hand-fit" --fine
```

使用空输出目录。省略两处 `--fine` 可改为每 5° 取样。无显卡时给截图场景加 `--headless` 只输出网格。TSV 保存在本机，仓库只保留[截图与验证摘要](../../docs/proof/hand-fit/README.md)。
