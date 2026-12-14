# 恐惧双厅 · 实机记录

基线 `3b10b7e`。Godot 4.7.2 官方版，Windows，Forward+，RTX 4060 Laptop，1280 × 720。均为游戏视口原生 JPEG，未重绘。入口按各自出生点取景，沿用同一瞄准点。第二关的出生位置随扩建前移。

| 房间 | 改造前 | 改造后 |
| --- | --- | --- |
| 第一关 | ![旧入口](before/fear_1.jpg) | ![悬眼拱厅](after/fear_1.jpg) |
| 第二关 | ![旧断桥](before/fear_2.jpg) | ![悬钟前庭](after/fear_2.jpg) |

[第一关紫晶眼灯](after/fear_1_iris.jpg) · [西侧高台](after/fear_2_loft.jpg) · [断桥增援](after/fear_2_crossing.jpg) · [桥下游魂](after/03-ghosts-under-the-break.jpg) · [后殿与第三波](after/fear_2_chancel.jpg)

## 复现

从工程根目录运行，godot 指向 4.7.2。

```text
godot --headless --import
godot --resolution 1280x720 --fixed-fps 60 res://tests/fear_sanctum_test.tscn -- --out=user://fear-proof
godot --headless res://tests/fear_playtest_test.tscn
```

取景与走路测试会暂停敌方行动，传送到指定观察点。后殿截图中未清掉前两波，故可同时看到第三波提示与 13 名剩余敌人。战役过门测试另用真实移动输入，脚本击杀敌人并选择奖励。敌人上坡测试独立开启爬行怪 AI。

## 本地验证

- 原生画面场景 109 项通过。检查两间战斗房与 Boss 房、桥下游魂、翻板、真缺口、两翼通行、18 级后殿石阶、22 个候选出生点的地面支撑、胶囊净空与导航连通。
- 无界面场景共 17 组通过，结果见 [验证摘要](checks.txt)。两份地图生成器重跑无额外差异。
- PR #420 复测时，凝视者和玩家保持 10 米间距，移到第一波的中轴测量，避免提前触发第二波。前摇实测 84 帧与 65 帧，无加成期望 64.2 帧。共鸣测试依次越过两条线，再检查清场、天赋球、额外 60 心尘和开门。两组均在默认及固定 23、60、120 FPS 下通过。固定 60 FPS 的一次共鸣测试退出时报告 5 个 ObjectDB 实例未回收。
- 在原始主线 3b10b7e 和此分支分别运行 combat_balance_bench，两边均通过全部 27 项，均在 Godot 无界面渲染后端打印相同的材质为空错误。该测试未加载恐惧关卡。
- 手动复核可从出生点前行，第一段尝试西侧坡道，中段跳断桥或沿东侧低桥绕行，第三段从右侧高台回到阶前。前压可叠波，后撤再进入不会重复刷怪。
- 未人工打通最高难度，未测低配 GPU 帧时间。改动前后图形取景退出均有 7 个 Texture RID 未释放的警告。
