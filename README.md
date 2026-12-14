# Battlefield Rouge

**怠惰 · 凝滞庭院（2026-11-18，#226）**　两小关新增侧台和双向坡道，门扉距离仍为 36 米。上方加入悬吊巨钟、断拱和浮空钟楼，Boss 房使用更大的巨钟。两房分别有 5 和 7 名守卫，身体和攻击采用怠惰的金黄色。迟滞者披黑底金线斗篷，持杖四连发。锚定者会绕开掩体并释放金色减速钟阵，退缩者发出留有安全缺口的金色低位波。凝胶异形把黏液抛向玩家脚下，落地形成减速、持续扣血的金黄色胶池。[设计、实机和验证](docs/proof/sloth-sanctum-combat/README.md)。

**恐惧战斗卡顿优化（2026-11-16，#219）：** 房间加载时准备3只待召唤幽魂、56块死亡碎片节点和馈赠目录，战斗中分帧补充/回收。保留幽魂表情、射杀、状态和真实碎片碰撞。本机原生首次召唤最长帧67.4→2.2–3.3ms，最后击杀首次弹卡264.9→43.8–44.0ms；奖励界面仍有构建开销，数据不代表所有设备。[测量、限制与验证](docs/proof/fear-hitches/README.md)。

**恐惧幽魂与爬坡修订（2026-11-16，#216）：** 紫色追魂新增平时到张嘴扑击的连续变化、正确嵌在嘴缘的上长下短獠牙、卷舌和飘动衣身；变形后的脸也能命中。修复爬行怪卡在坡口的问题，现可爬上两侧高台攻击，移速5米/秒、扑击前摇0.65秒、恢复1.6秒，基础伤害仍22。[当前说明](docs/enemies/FEAR_MORPH_CRAWLER.md) · [原生动画与验证](docs/proof/fear-morph/README.md)。

**恐惧引魂者（2026-11-15，#213）：** 两小关各新增1名持镰刀的紫黑斗篷敌人，分别为4/5名敌人。它蓄势召出最多3只紫色追魂，7米/秒飞行，接近1.8米后预警0.55秒再扑击，每只基础伤害8、命中或扑空后消散；可射杀、走位或用掩体规避。击倒引魂者会清除其追魂，保持正常清场和出口。白色圣殿、高空景观幽魂与新版轻柔水声保留。[敌人说明](docs/enemies/FEAR_REAPER.md) · [实机与验证](docs/proof/fear-reaper/README.md)。

**恐惧白色圣殿（2026-11-15，#211）：** 两小关与Boss房已接入白色尖拱柱廊、紫色嵌纹、断墙与远处的窥视巨眼；每房6只半透明幽魂在高空缓慢游荡。第二小关为断柱版本，Boss保留开阔台面。两侧增加1.2米高台和缓坡，出生到出口仍36米，宏大感来自外围与高处。[场景设计](docs/levels/FEAR_LEVEL_DESIGN.md) · [原生截图与验证](docs/proof/fear-sanctum/README.md)。

**涉水轻柔版（2026-11-11）：** 按试玩反馈继续降低水声：合成增益0.80→0.38，播放电平-13→-17dB，进一步平滑高频，起止改为75ms淡入/180ms淡出。[轻柔步行试听与验证](docs/proof/sorrow-water-soft/README.md)。

**涉水音色续改（2026-11-11）：** 悲伤行走和冲刺已改为我们自己的水流/涟漪合成音，参考用户录音的轻柔质感，运行时不使用该录音。去掉原低频敲击，首尾柔和淡化，原触发节奏保持。[步行试听与验证](docs/proof/sorrow-water-audio/README.md)。

**当前反馈与编排修订（2026-11-11，#207）：** 正式四领域接入受击红色屏幕边缘，真实扣血即出现，0.55秒淡出，中心瞄准区保持清楚；护盾完全吸收不闪红。悲伤背景雨声移除规律短促敲击，并用0.25秒重叠衔接4秒循环，玩家正常枪声保留。正式新局已恢复种子控制的**四领域随机顺序**，每个领域仍是两小关加Boss，难度仍按深度增加；前轮30点坠落与Boss修订保留。[原生截图、音频对比与验证](docs/proof/hit-rain-shuffle/README.md)。

**当前试玩修订（2026-11-11，#205）：** 审判之瞳也在加载时准备56块碎片碰撞，击杀复用，避免死亡时秒级停顿。愤怒 Boss 新增三轮定向齐射（每轮5弹，10伤/发、24米/秒）及三点地面晶刺（预警1.2秒、半径1.6米、18伤），保留1.5秒反击窗口；伤害随领域深度倍率增加。悲伤敌人脚下向外扩散的哭波和 Boss 潮波统一为蓝色。恐惧坠落现在扣 **30点生命** 并返回上次稳定平台，落点被挡时退回入口安全位；扣至0生命时才死亡。验证与实机图见[本轮修订](docs/proof/realm-balance/README.md)。

**恐惧关卡基础修复：** 普通恐惧敌人的56块死亡碎片碰撞同样缓存。清场领取馈赠后，跟随屏幕上的“下一关门扉”方向和距离，靠近亮起的绿色门框按 F；Boss 关先拾取碎片。[前轮证明](docs/proof/fear-playtest/README.md)保留当时固定恐惧→怠惰→愤怒→悲伤及直接坠落致死的历史；当前顺序为随机，坠落规则为30点生命。固定顺序仅供专门的恐惧诊断场景使用。

**Windows 启动修复（2026-11-11）：** 双击根目录的 `启动游戏.cmd`。启动器先显示资源准备提示，使用 Godot 4.7.2 完成增量导入和全局脚本类索引更新，再打开游戏，避免更新源码后沿用旧缓存而停在黑屏/Godot 标志。初次准备可能需要几十秒；失败时显示日志位置，不继续启动空场景。默认寻找项目同磁盘 `godot` 目录下的标准版引擎，也可用 `GODOT_EXE` 指定可执行文件。保留现有用户存档位置。复现与验证见[启动器修复记录](docs/proof/startup-launcher/README.md)。

普通启动现在先自动播放 Pride 开场：点击画面或按 Enter / 空格逐句推进，右上角可跳过。确认“开始行动”后先淡黑并显示“加载中…”，再加载第一关、淡入原来的开局增益三选一；关卡资源读取失败时可重试或退出，见 [开场加载卡住修复](docs/proof/loading-stall/README.md)。之后继续两小关与 Boss，死亡重开不重播开场。双击原有的本地“启动游戏.cmd”即可看到；编辑器请用 F5 运行项目。直接运行战区场景、指定 fixture 或使用 `--skip-opening` 会跳过开场。接入说明见 [ADR 0009](docs/adr/0009-pride-opening-bootstrap.md)。

游戏方向见 [Creative Vision](docs/CREATIVE_VISION.md)：抽象精神世界里的 FPS 肉鸽，头顶的皇冠 Pride 引导玩家逐层消灭心魔，最后与 Pride 和解；第一层是 Sloth（[关卡设计](docs/levels/SLOTH_LEVEL_DESIGN.md)）。武器系统现已迁移至一枪一刃（Epic 1），其余关卡流程仍沿用原型。

**Epic 1 测试台：** `godot --path . res://tests/combat_bench.tscn`，可测试手枪点射与重组、短刃吸附/弹反/敲钟和全身 0–4 级裂痕及低头身躯感知。设计取舍见 [ADR 0014](docs/adr/0014-epic1-mind-arsenal.md)。

**Sloth 可玩整合草稿（2026-11-08，紧凑战场修订）：** 本分支基于已合并场景备案的 main `fe0e1c9`。两小关的实际战斗核心改为 40×48 米，出生点到据点恢复旧版的 **22 / 24 米**（上一版为 103 米）；外围柱廊、云海与浮岛保留宏大尺度。Boss 使用直径 50 米的实际战斗台，外侧圣殿、巨环、钟摆和悬浮建筑作为景观。已接入守卫、增援、据点挥刃敲击、插旗冲击波、增益台、三次选卡、Boss 核心、胜负和重开。两小关分别有 5 / 9 名 Sloth 守卫；Boss 沿用原型大敌人及规则，配 9 名新小怪。披风迟滞者仍是 2 秒蓄力、最后 0.45 秒锁向的四连弹，间隔 0.18 秒、9 伤/发、40 米/秒，结束后留 1 秒反击窗口。完整巨像、休憩区与战后变化后续制作。当前波次、实机图和验证见[波次微调](docs/proof/wave-tuning/README.md)，持续反击盾与主动性机制见[前轮说明](docs/proof/counter-pressure/README.md)；[紧凑战场证明](docs/proof/sloth-compact/README.md)记录缩图阶段，[首次整合证明](docs/proof/sloth-integration/README.md) 保留宽场版本的历史数据。

[Sloth 场景备用预演](prototypes/sloth_scene_reserve/README.md)与[敌人备用包](prototypes/sloth_enemy_reserve/README.md)仍保留此前隔离版本的历史；本分支运行时使用 `environments/sloth/` 与 `actors/enemy/sloth/`，不依赖备用工程。

第一人称科幻射击肉鸽。枪感与本局构筑靠拢《Deadzone Rogue 2》。小关先把守卫清掉，再用短刃敲击据点；完美打击会加快这一下。赐福每清完一个房间领一次（4 领域 × 3 房，最多 12 次），开局另有一次三选一；发牌从全部 54 张里抽，强化卡必须先有同系核心。死亡后从头开始。

设计以 [docs/MVP_Scope.md](docs/MVP_Scope.md) 和 [docs/Cut-001b.md](docs/Cut-001b.md) 为准（课程：腾讯游戏学堂《AI游戏进化论》EP.04）。验收是 AC-01 至 AC-08。临时默认：完美窗口 ±150ms，普通挥刃 +10%，完美 ×2.0。

**现在能玩的构建（旧 Zone 原型；正式流程见 `zone/realm_stage.gd`，赐福改为每清一个房间领一次）：** `maps/zone_1.tscn`（5 个守卫）和 `maps/zone_2.tscn`（9 个守卫）是清守卫 → 用短刃敲击靠后的据点 → 插旗。据点开放后，后方每10秒刷4只增援，场上最多8只；插旗冲击波让小怪逃向后方刷怪点后消失。旗旁增益台按 F 才选通关增益（AC-01、AC-03、AC-04）。`maps/boss.tscn` 是 Boss 关：1 个大敌人加9个小敌人。Boss 活着时核心不能砸；打倒后一刃击碎，没有增援、冲击波和增益台，然后胜利，阵亡失败（AC-02）。当前仅保留黑晶手枪与意志短刃：左键半自动点射，右键 ADS，R 晶体重组，V / 鼠标侧键快捷挥刃；滚轮切枪、Q 切刀和狙击倍率循环已移除。三派九增益与 3 次选择已接入（AC-04、AC-08）：开局前 1 次仍是弹窗；两个小关结束各 1 次改在增益台；小关 2 和 Boss 进场不选；Boss 后不选。（原为小关 1 前、后；小关 2 前、后；Boss 前，共五次。）自身护盾按 G，任意技能卡解锁。增援节奏在 `zone/reinforcement_config.tres`，见 [ADR 0007](docs/adr/0007-reinforcements-shockwave-pedestal.md)。

- 引擎：Godot 4.7.2（Forward+）。用编辑器导入本目录的 `project.godot`。
- **WSL → Windows 本地秒开试玩**：Windows Godot 直接跨 `\\wsl.localhost`（9P）打开工程会有明显扫描卡顿；运行 `bash tools/sync_win_play.sh --import --launch` 可将运行时文件增量同步到本地 NTFS（默认 `D:\Game_Dev\Battlefield_Rouge_Play`，保留目标 `.godot/` 缓存）并预热打开编辑器。常用选项：`--dest <path>`、`--clean-cache`、`--dry-run`。
- 当前操作：WASD 移动，Shift 冲刺，空格跳；左键黑晶手枪点射，右键 ADS 聚焦，R 晶体重组（打空自动重组）；V / 鼠标侧键挥意志短刃，可斩击、弹反、在据点前按节拍敲钟。G 护盾，C 投掷危险弹匣（增益解锁），F 增益台交互，F3 调试，Esc 暂停/释放鼠标。已移除滚轮切枪、Q 切刀和 E 锤。开局增益界面按 1–3 或点击选择；结算界面按 R 重开。
- 九增益：枪械、刀具、技能各三张，每次每派一张，可专精或混搭、重复叠加。前三次界面覆盖全部九张。危险弹匣、子弹收藏家、反击护盾分别提供最后一发耗尽时立即获得、按 C 主动投掷的爆炸弹匣，挥刀弹反收藏，以及持续蓄伤、满盾自动/再次 G 手动释放的 7 米反击波。刀具卡作用于意志短刃。危险弹匣最多持有一枚，无备用弹也能在打空时获得；投速 24 米/秒，投出后 1.5 秒引信，离敌人 0.5 米内或碰墙、地面提前引爆。爆炸半径 6 米，每层伤害为 120→60（1.5 米内全伤、6 米边缘半伤），配强化的橙色波前与厚环。数值是可调试玩默认，完整触发和限制见 [当前九增益](docs/Buff当前实现.md)，本次决策见 [ADR 0010](docs/adr/0010-empty-magazine-blast.md)，验证与截图见 [空仓即得弹匣证明](docs/proof/empty-magazine/README.md)；[主动弹匣与扩大盾波](docs/proof/active-buffs/README.md) 和 [AC-04 / AC-08 Proof](docs/proof/ac-04-ac-08/README.md) 保留历史版本事实。
- 图形 HUD：右下 `AbilityBar` 使用 G 护盾、V 近战和 C 弹匣方形槽。C 未解锁时锁定；有危险弹匣增益但未持有时暗态显示 `0/1`，最后一发打空获得弹匣后立即亮起显示 `1/1`，按 C 投出后回到 `0/1`。弹匣不占用护盾的角标；生命、冲刺充能、武器面板及上方目标与增益图标栏沿用当前布局，见 [空仓即得弹匣证明](docs/proof/empty-magazine/README.md)。
- 紫盾反馈：G 开盾显示有内外轮廓的分层紫色盾缘，中心保留瞄准视野；挡伤时亮闪，反击卡同时显示蓄能。成功反击时，第一人称双层波纹与世界中的厚波前向外扩散，配独立能量声；波前到达水平 7 米后短暂停留再淡出。反击卡开盾后无时间上限，默认容量100点，满盾自动反击、再次G可提前释放，伤害为实际吸收量×卡层数，释放后冷却8秒；破盾一击的超量部分正常扣血。未选反击卡的普通盾仍是2秒/8秒。
- 节拍普通 +10%、完美 +20%、窗口 ±150ms：`zone/capture_config.tres`；Boss 核心一刃 100%。唯一手枪与短刃参数：`weapons/obsidian_pistol/obsidian_pistol.tres`、`weapons/mind_blade/mind_blade.tres`。
- 无界面检查：`godot --headless --path . res://tests/capture_hammer_test.tscn`、`res://tests/boss_test.tscn`、`res://tests/melee_test.tscn`、`res://tests/weapons_test.tscn`、`res://tests/dash_test.tscn`、`res://tests/firing_position_test.tscn`、`res://tests/hud_test.tscn`、`res://tests/active_magazine_test.tscn`、`res://tests/shield_visual_test.tscn`、`res://tests/buff_run_test.tscn`、`res://tests/combat_traits_test.tscn`、`res://tests/school_icons_test.tscn`、`res://tests/reinforcement_test.tscn`。剪影证明：近战 `godot --path . res://tests/melee_proof.tscn -- --out=docs/proof/melee`（要窗口），枪的姿势帧在 `docs/proof/guns/`；冲刺 HUD 证明：`godot --path . res://tests/dash_proof.tscn -- --out=docs/proof/dash`（要窗口），图在 `docs/proof/dash/`。
- 复现一局（AC-07）：`fixtures/` 里是命名起点 FX-001（新开一局）和 FX-002（Boss 起点）。游戏里用 `godot --path . -- --fixture=FX-002` 从该起点开始，F3 调试条显示起点和种子，死亡后重开回到同一起点。复现检查：`godot --headless --fixed-fps 60 --path . res://tests/fixture_test.tscn`，机器人把每个起点打几遍并比较哈希，要加 `--fixed-fps 60`。指定 fixture 的测试首轮也由测试会话加载战区，避免正式启动逻辑提前加载一次。做法和限制见 `docs/adr/0005-reproducible-runs.md`，当前哈希和历史版本见 [issue #14 证明](docs/proof/issue-14/README.md)。
- 当前武器使用 Blender 制作的原创 GLB，以 SUPERHOT 的不规则切面和平面着色为建模参考；历史源素材和导出工具保留供溯源，详见 `docs/ASSETS.md`。
- 当前战区：`maps/zone_1.tscn`、`maps/zone_2.tscn`、`maps/boss.tscn`，由 `tools/gen_zones.py` 生成，改布局请改脚本再重新生成。
- 文档：`docs/GDD.md`、`docs/Core_Loop.md`、`docs/Priority_Backlog.md`、`docs/bible/`；架构：`ARCHITECTURE.md`；术语：`GLOSSARY.md`；决策：`docs/adr/`；待优化：`TODO.md`；贡献：`CONTRIBUTING.md`。
