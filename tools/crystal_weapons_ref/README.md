# 第一视角参考底模与双锚点武器管线

本目录存放从生产 `Player` 场景导出的第一视角参考资产，供 Blender 5.2 建模/微调 Crystal 武器时作为 1:1 背景参考系（已放 `.gdignore`，不作为游戏运行时资源导入）。

## 文件说明

- `fp_hands_ref.glb`：武器握把局部系（原点 = 右手握把中心，`+Y` 向上，`-Z` 朝前）下的第一视角参考：
  - `RightGripRef / RightHandRef`：生产右手网格与握把原位；
  - `LeftGripRef / LeftHandRef`：生产左手网格与默认托底原位；
  - `CameraRef / CameraFrustumRef`：75° FOV（16:9）腰射相机位姿与视锥线框；
  - `AdsCameraRef`：58° FOV 开镜相机参考位姿；
  - `LeftShoulderRef` / `RightShoulderRef` / `LeftElbowRef` / `RightElbowRef`：肩肘骨参考点。
- `fp_hands_ref.json`：精确数值（相机位姿、FOV、近裁剪面、左右臂最大可达距离等）。

## 1. 重新导出参考底模（Godot 无头）

当主角手型或第一视角相机偏移更新后，重新生成参考底模：

```bash
godot --headless --path . res://tools/export_fp_hands_ref.tscn
```

## 2. 从 CC0 源生成 Crystal 武器并保存可编辑 `.blend`

在 WSL 下调用 Windows Blender 5.2（注意将 `$BLENDER` 指向本机 `blender.exe` 并传入 `wslpath -w` 路径）：

```bash
"$BLENDER" --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python "$(wslpath -w tools/blender_crystal_weapons.py)" -- \
  --source-root "$(wslpath -w third_party_sources)" \
  --weapons rifle --save-blend
```

- 默认会在 `third_party_sources/work_blends/<name>.blend` 保存可编辑工程（不进 Git 仓库）；可用 `--blend-dir` 自定义目录。
- `.blend` 中分为两个集合：
  - `Weapon`：武器根 `<Name>Crystal`、Crystal 网格、`Muzzle` 空物体、`LeftGrip` 空物体；
  - `Reference`：参考双手、相机视锥、真实第一视角预览相机 `FP_PreviewCamera`（在 Blender GUI 按小键盘 `0` 切换）、以及左臂最大可达范围线框球 `LeftArmReachRef`。
- `LeftHandRef` 已挂在 `LeftGrip` 下：在 Blender GUI 中直接平移或旋转 `LeftGrip`，参考左手会 1:1 实时跟随，导出后在 Godot 运行时完全复现。

## 3. 从手工微调后的 `.blend` 一键重新导出

在 Blender GUI 中调整好枪身、`Muzzle` 或 `LeftGrip` 并保存后，无需修改任何坐标脚本，直接一键重新导出 `.glb` 与 `*_view.tscn`：

```bash
"$BLENDER" --background --factory-startup --disable-autoexec --python-exit-code 1 \
  --python "$(wslpath -w tools/blender_crystal_weapons.py)" -- \
  --from-blend "$(wslpath -w third_party_sources/work_blends/rifle.blend)"
```

## 4. Godot 侧 `LeftGrip` 契约

- `actors/player/shadow_body.gd` 在定位左手时，优先从当前武器视图读取 `LeftGrip`（直接子 `Marker3D` 或嵌套 `Node3D`）：
  - 有 `LeftGrip`：左手整体刚体吸附至 `LeftGrip` 世界位姿；可选在节点 `metadata` 中配置：
    - `grip_tightness`（`float` `0.0..1.0`，默认 `0.0`）：控制非挥刃时的左手握紧程度（`BladeGrip` 形态键基础权重）；
    - `grip_pose`（可选字符串别名：`"open"` / `"closed"` / `"tight"` / `"blade"`）；
    - `elbow_pole`（可选 `Vector3`，自定义左肘极向量）。
  - 无 `LeftGrip`（如黑晶手枪）：无缝回退至默认托底偏移，100% 向后兼容。
- 挥刃时左手仍接管意志短刃并在收刀后按 `REGRIP_TIME` 平滑回到当前武器锚点与握紧权重。
