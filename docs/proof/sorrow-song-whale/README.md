# 沉歌鲸与淹水王厅

Godot 4.7.2 Windows Forward+，RTX 4060 Laptop，1440 × 900。截图来自正式战役的 `maps/realms/sorrow_boss.tscn`。取景时隐藏玩家和 HUD，入口、侧面和眼部定格观察，鸣纹和下潜使用实际技能状态。

| 水庭与宫殿 | 沉歌鲸 |
| --- | --- |
| [入口及整座王厅](01-entrance.jpg) | [侧面、胸鳍与背晶](02-whale.jpg) |
| [站在洞口看被淹的大厅](06-flooded-hall.jpg) | [半阖眼睑与泪痕](05-eye.jpg) |
| [下潜](04-dive.jpg) | [长鸣蓄力](03-song.jpg) |

| 低位避浪台 | 高位避浪台 |
| --- | --- |
| [斜卧断柱](07-fallen-shaft.jpg) | [碎裂地面拼花](08-mosaic.jpg) |
| [扇形残阶](09-fan-stairs.jpg) | [翻覆的涡卷柱头](10-column-capital.jpg) |

运行 `tests/sorrow_monolith_proof.tscn` 可重新拍摄十张图片。`tests/sorrow_whale_basin_test.tscn` 使用正式战役房间和玩家输入，检查无跳跃涉水进入大厅、殿内漩涡、从水中跳上四处遗迹及落脚高度。它另外延长一次出招倒计时，验证沉歌鲸沿岸完整绕行，并检查时停与水退后的碎石。`tests/sorrow_monolith_test.tscn` 覆盖鸣波、拍水、潜渊、涡流、碎裂与温润碎片。

同一套 12 项水庭检查在无界面和 Windows Forward+ 各通过一次。角色从水庭沿地面前进 18.03 米进入王厅。四次跳跃落定后，断柱、残阶、柱头、拼花地坪上的脚部高度依次为 0.64、0.63、1.20 和 1.22 米。原生窗口退出时 Godot 报告 7 个纹理 RID 尚未释放。

## 巨浪与破水

[甩尾巨浪](11-giant-wave.jpg) · [固定红圈预警](12-breach-warning.jpg) · [鲸首破水](13-breaching-whale.jpg)

通过 `tests/sorrow_monolith_proof.tscn -- --attack-proof` 重拍这三张实机图。Boss 测试验证 2475 点基础生命、巨浪命中、玩家走出红圈躲开破水、站在圈内只受一次伤以及时停冻结预警。水庭测试使用正常跳跃输入验证浅水越浪。二阶段测试检查第二道浪按时释放以及 Boss 阵亡时取消待发巨浪。
