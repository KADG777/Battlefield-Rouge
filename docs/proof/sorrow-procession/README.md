# 悲伤前两关的送别遗迹

在 Godot 4.7.2 Windows Forward+ 的正式场景中用玩家相机拍摄，分辨率 1440 × 900。入口前后图使用同出生点和同方向。

| 房间 | 改造前 | 改造后 | 路线与细节 |
| --- | --- | --- | --- |
| 送别水庭 | [入口](before/room-1-entry.jpg) | [入口](after/room-1-entry.jpg) | [守候石像和残烛](after/room-1-votives.jpg) |
| 沉没回廊 | [入口](before/room-2-entry.jpg) | [入口](after/room-2-entry.jpg) | [西侧干廊](after/room-2-raised-walk.jpg)、[东侧望向后场](after/room-2-rear-archive.jpg) |

运行 `tests/sorrow_court_proof.tscn` 可验证实际角色走过两室的路线，同时检查射线遮挡、导航、漩涡避让、冲刺脱困和清场后按 F 过门。传入 `-- --visual-only --out=res://docs/proof/sorrow-procession/after` 可取景。难度曲线 B 的回归测试从正式战役场景检查后场出生、导航可达和原有确定性波次机制。

两关共 67 项检查，无界面与 Forward+ 各通过一次。实测西廊能在不跳跃时从坡脚登上，东侧能始终贴着水面绕至后场。哀鸣者绕过塌桥后重新取得射线。原生窗口退出时仍报告 7 个纹理 RID。
