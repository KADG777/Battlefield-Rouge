# 主菜单 · 四境裂晶

在 Godot 4.7.2 Forward+ 中用隔离档案运行正式启动场景。左侧徽记、字标、菜单分三层排布。右侧 3D 主角继续按进度显示悬冠、裂痕与金缮。

| 1600×900 初始档案 · 020b13e | 1600×900 初始档案 · #521 |
| --- | --- |
| ![原双行标题](before.png) | ![四境裂晶与皇冠徽记](fresh.png) |

| 1024×768 续关 | 1600×900 和解后 |
| --- | --- |
| ![含摘要和五项操作](resume.png) | ![金缮肖像与选项](reconciled.png) |

## 复查方法

在仓库根目录执行以下命令，替换最后一个参数即可更换截图目录。再将分辨率换成 `1024x768` 重跑。

```sh
godot --resolution 1600x900 --audio-driver Dummy res://tests/title_screen_test.tscn -- --title-proof-dir=artifacts/title-wide
```

两个分辨率各通过 25 项检查，包含首次启动、设置、续关和和解后截图。旧版测试在有画面的模式下会立即读回设置，早于关闭动画结束时的保存。现在仅在窗口仍打开时等待 `closed` 信号。设置保存和菜单行为保持原样。

另以 `--headless` 运行 `title_and_modal_ornaments_test`、`title_screen_test`、`title_hub_resume_test`，共通过 137 项检查。进入战区时仍有原有导航网格取整警告。详见[日志摘要](checks.txt)。
