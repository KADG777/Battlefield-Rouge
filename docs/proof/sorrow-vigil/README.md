# 悲伤普通敌人试作 · 送别水庭

在 Godot 4.7.2 中运行 `res://tests/sorrow_realm_bench.tscn`。点击开始，Esc 暂停并释放鼠标，Enter 重新布置三名敌人。此处为了方便观察，把三人排在玩家前方 8 米。战役仍用原出生点、波次和生命值。

![三人同场](bench.jpg)

| 角色 | 站姿 | 蓄力 | 背面 |
| --- | --- | --- | --- |
| 负钟人 | ![负钟人](bell.jpg) | ![举钟](bell-cast.jpg) | ![钟背](bell-back.jpg) |
| 送灯人 | ![送灯人](vigil.jpg) | ![展瓣](vigil-cast.jpg) | ![背饰](vigil-back.jpg) |

- **溶蚀者**仍潜入镜水，从背后冒出。外观、伤害与潜水节奏保持原样。
- **负钟人**把水庭的丧钟背在肩上。双臂举起时离开蓝圈。钟击落空，便能在接下来 2 秒里摆脱这名敌人的重压。瞄准钟身按身体伤害计算。
- **送灯人**守着一盏眼泪形的莲灯。背饰展开时，普通命中灯芯可令这次的三道水刃消失，哭波仍然扩散。命中面具或暴击仍会打断整个引导。背饰是装饰，灯芯按身体伤害计算。

## 验证

用 `res://tests/sorrow_vigil_proof.tscn -- --out=<绝对目录>` 在正式第一关拍摄单体。保留场景原有光照，隐藏 HUD 和其他敌人。三人同场图来自独立试玩场。无界面运行试玩场 240 个物理帧后，记录到潜水、钟击、哭波各一次，失焦后暂停并释放鼠标。

Godot 4.7.2 的七组测试共 546 项通过。原生截图退出时仍有改造前就存在的 7 个 Texture RID 警告。尚未人工通关或评估高难度平衡。

| 测试场景 | 通过 |
| --- | ---: |
| sorrow_realm_test | 33 |
| sorrow_water_test | 33 |
| realm_enemy_identity_counters_test | 43 |
| realm_balance_test | 21 |
| realm_wave_encounter_test | 96 |
| sorrow_monolith_test | 58 |
| campaign_realms_test | 262 |
