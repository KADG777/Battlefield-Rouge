# WEEK-13 开发周报

> 教学周第 13 周。覆盖 `WEEK-12`（截至 `c848b0f`，2026-12-02）之后至本次复盘（`origin/main` `1e0a1b3a`，2026-12-08）的全部增量开发。

## 一、基本信息

| 项目 | 内容 |
| --- | --- |
| 教学周 | 第 13 周（`WEEK-13`） |
| 文档类型 | 单周增量 |
| 统计区间 | 2026-12-02 — 2026-12-08（`c848b0f..origin/main`，共 46 次提交） |
| 提交数 | 46 次（普通提交 45 次，合并提交 1 次：`6daf89e3`） |
| 起止提交 | `0e67820e`（2026-12-02，`c848b0f` 之后首个提交）→ `1e0a1b3a`（2026-12-08，`origin/main` 当前顶端） |
| 改动规模 | 607 个文件，+66,262 / −2,775 行（`git diff --shortstat c848b0f..origin/main`） |
| 引擎 | Godot 4.7.2（Forward+，Jolt 物理） |
| 分支 | `origin/main`（`1e0a1b3a`） |
| 小组编号 | 1 |
| 文档负责人 | 张琰翔 |
| 运行日期 | 2026-12-09 |

## 二、本周目标

1. **M1–M5 元系统一次贯通**：心尘软货币、PULSE 第四核心槽与心灵共鸣（M1）；多门房间图、王冠补给商店、傲慢敕令与潜意识裂谷（M2）；认知重铸锤目录与 30 把锤（M3）；皇冠双镜与心灵锚纪念物（M4）；完美敕令 Heat、武器方面与极端措施 Boss（M5）。
2. **Hades 风格 UI 与战斗反馈重构**：CrystalStyle V3 哑光黑曜石基线（Wave 1）、战斗外界面统一（Wave 2）、极简底部 HUD、三行选择器与机制词条、房间清空 hitstop 与水晶赐福球生成。
3. **武器系统与领域关卡收尾**：M0 武器目录与军械库、四把水晶武器与激光过热/水晶重组；悲伤、怠惰、恐惧、愤怒四域普通关与 Boss 场景美术重建。

## 三、开发与改进

### 3.1 领域关卡重建与敌人调整（12-02 — 12-06，12 次提交，何承泽）

- `3f2c7d20`（#330）：愤怒普通第 2 关加入坡道与可运作熔炉场，随后补中场运料区取证。（[证明](../proof/wrath-cover-lanes/README.md)）
- `23cd487d`（#333）、`dc07a026`（#335）：只提高第二房波次数量；熔窑盾卫在掩体后保持移动。
- `8ccc9943`（#337）：重建悲伤 Boss 沉歌鲸与淹水王厅。（[证明](../proof/sorrow-song-whale/README.md)）
- `80172e87`（#339）：重建悲伤前两关的送别水庭与沉没回廊。（[证明](../proof/sorrow-procession/README.md)）
- `70ee22d8`（#341）：以可涉水横切的祭池、双弧石路与六座石屏重做悲伤第二关。（[证明](../proof/sorrow-annular-walk/README.md)）
- `b9be1b68`（#343）、`3847d5f8`、`6daf89e3`（#346）：建成怠惰配重检修庭与两波遭遇，再以停摆钟房分隔前后庭院。（[庭院证明](../proof/sloth-counterweight-yard/README.md)、[钟房证明](../proof/sloth-clockhouse/README.md)）
- `3d715622`（#347）：重建恐惧第二关短断桥与桥下幽灵。（[证明](../proof/fear-broken-crossing/README.md)）
- `b73046a2`（#357）：愤怒 Boss 平台光照与铺装对齐熔窑。（[证明](../proof/wrath-boss-kiln-look/README.md)）
- `51a0361c`（#359）：加入草帽蓄能法师并精简怠惰战斗波次。（[证明](../proof/sloth-charge-mage/README.md)）

### 3.2 武器系统 M0 与军械库（12-02 — 12-05，9 次提交，张琰翔）

- `0e67820e`（#331）：删除 `sloth_boon_traits_test` 中重复的 `enemy_killed` 信号。
- `19e2c868`（#348）、`85427534`（#349）：四把水晶武器视图资产；M0 武器目录、局外武器持久化与 `WeaponData` 契约。
- `584725a0`（#350）：Hades 风格武器军械库 UI 与 `Player.equip_weapon`。
- `4777b437`（#351）：重做黑曜石左轮，新增扇形锤、转管、光束与等级缩放。
- `7c7abee1`（#352）：LeftGrip 双锚第一人称手部 rig、FP 参考导出与可编辑 `.blend` 水晶武器管线。
- `86b28581`（#353）：四武器 `.tres` 配置、程序化枪声与 `weapons_arsenal_test` 集成测试。
- `5b168074`（#354）、`75f4841d`（#355）：以 Judge 霰弹枪与双锚 FP 握持重做四把水晶武器，并接通扇形锤音效、转管移速缩放与等级特殊倍率。

### 3.3 M1–M5 元系统（12-07，张琰翔）

- M1：`fcd752ff`（#360）心尘局内软货币与 HUD 徽章；`e42e088b`（#361）PULSE 第四核心槽（C 键）、4 张罪孽脉冲卡与 `DualBoonManager` 修复；`e6a52200`（#363）心灵共鸣 Pom 升级与 `ResonancePicker`；`b0376faf`（#362）处理 M1-1 审查 P1（俯仰瞄准、恐惧弱点暴击、怠惰钟清理、悲伤贴脸清除）。
- M2：`894a103f`（#364）RealmStage 多门出口与 RunDirector 5-6 房图；`e405feda`（#365）王冠补给商店与盾装精英小 Boss；`2964ba79`（#366）傲慢 12 张中立敕令与 PRIDE 门；`a802334b`（#367）潜意识裂谷传送门与 8×8 混沌诅咒/祝福引擎。
- M3：`6ef2eb31`（#368）认知重铸锤目录、门/商店接线与 `HammerPicker`；`0b7cc256`（#370）18 把弹道锤与晶体 VFX；`b9f1df3b`（#369）12 把黑曜石加特林与棱镜激光锤。
- M4：`6749fe51`（#371）皇冠 8 行双镜、MetaProgression v1→v2 无损迁移与 CrownForge UI（[证明](../proof/m4-1/01_crown_forge_dual_mirror.png)）；`5f56aab9`（#372）8 件心灵锚纪念物、3 星进度与 StasisHub 柜（[证明](../proof/m4-2/01_stasis_hub_cabinet_3d.png)）。
- M5：`e5e61356`（#373）完美敕令 Heat 1–16 与 5 武器 16 档悬赏账本（[证明](../proof/m5-1/01_stasis_hub_edict_altar_3d.png)）；`e5d6b168`（#374）5 武器 × 3 方面共 15 方面与黑曜石军械库（[证明](../proof/m5-2/01_weapon_aspects_armory_ui.png)）；`23082d44`（#375）极端措施 1–4 领域 Boss 与 Pride 三阶段破碎皇冠（[证明](../proof/m5-3/02_pride_p3_shattered_crown.png)）。

### 3.4 Hades 风格 UI 与战斗反馈（12-07 — 12-08，张琰翔）

- `bfd61e4b`（#376）：V3 哑光黑曜石 CrystalStyle 基线与战斗 HUD 改造（Wave 1）。（[证明](../proof/crystal-hud-wave1/01_combat_hud_sloth_full.png)）
- `1151443b`（#377）：标题、暂停、设置、结算、图鉴、枢纽边界与全部选择器统一到 CrystalStyle（Wave 2）。（[证明](../proof/crystal-ui-wave2/01_boon_picker_crystal.png)）
- `77bb553f`（#378）：Hades 风格极简底部 HUD 与动态无标签微托盘。（[证明](../proof/hud-minimal/02_active_cooldown_micro_tray.png)）
- `d6a94dc5`（#379）：修复 `stagnant_pulse` 锁定与 `laser_refractor` 独立冷却在 AbilitySlot 中的表现。
- `4e6a1f13`（#380）：Hades 三行选择器与按需机制词条（`MechanicGlossary`、`PickerMechanicPanel`）。（[证明](../proof/hades-pickers/02_boon_picker_hover.png)）
- `2cf2249d`（#387）：居中 Hades 选择器、对齐 ActionBar、词条精简为关键词。
- `8466605d`（#388）：房间清空 hitstop、面向玩家的水晶赐福球生成与开局入口球。（[证明](../proof/hades-boon-orb-spawn/03_orb_crystallize_rise_in_front.png)）

### 3.5 武器手感与视觉效果打磨（12-08，张琰翔）

- `2dd0f8e2`（#384）：激光过热赌博重做与四武器水晶重组换弹视图。（[证明](../proof/weapon-reassembly-laser/03_laser_reassembly_compare.png)）
- `1e0a1b3a`（#385）：加特林低挂携带/缩放/枪管旋转与步枪紧凑 ADS 间隙；提交标题带 `[DO NOT MERGE]` 标记，当前位于 `origin/main` 顶端。（[证明](../proof/gatling-right-click-spinup/04_gatling_seamless_fire.png)）

## 四、验证结果

### 4.1 `docs/proof/` 已有验证记录

- **2026-12-03**，[sorrow-song-whale](../proof/sorrow-song-whale/README.md)：Godot 4.7.2 Windows Forward+ 原生截图与检查通过；12 项水庭检查在无界面和 Forward+ 各通过一次，角色沿地面前进 18.03 米进入王厅，四处遗迹落脚高度 0.64 / 0.63 / 1.20 / 1.22 米；`tests/sorrow_whale_basin_test.tscn`、`tests/sorrow_monolith_test.tscn` 覆盖鸣波、拍水、潜渊、涡流、碎裂与时停水退；`tests/sorrow_monolith_proof.tscn -- --attack-proof` 重拍巨浪与破水三图。
- **2026-12-03**，[sorrow-procession](../proof/sorrow-procession/README.md)：两关共 67 项检查，无界面与 Forward+ 各通过一次；`tests/sorrow_court_proof.tscn` 验证实际角色走过两室路线、射线遮挡、导航与漩涡避让。
- **2026-12-05**，[sorrow-annular-walk](../proof/sorrow-annular-walk/README.md)：`tests/sorrow_court_proof.tscn` 下无界面与 Windows Forward+ 各通过 70 项普通关专项；战役 177 项、难度 B 154 项、水面 33 项、沉歌鲸水庭 13 项通过。
- **2026-12-05**，[sloth-counterweight-yard](../proof/sloth-counterweight-yard/README.md)：怠惰庭院 88 项、波次 69 项、完整战役 177 项、难度曲线 B 154 项、房间交接 27 项、沉眠巨像 55 项通过。
- **2026-12-05**，[sloth-clockhouse](../proof/sloth-clockhouse/README.md)：怠惰庭院 89 项、波次 69 项、完整战役 177 项通过。
- **2026-12-05**，[fear-broken-crossing](../proof/fear-broken-crossing/README.md)：Godot 无界面 66 项、Windows Forward+ 71 项通过；爬行者 18 项、引魂者 27 项、完整战役 177 项、天赋球 115 项通过；PR #347 通关回归在无界面默认运行与固定帧率下各通过 37 项。
- **2026-12-06**，[wrath-boss-kiln-look](../proof/wrath-boss-kiln-look/README.md)：Boss 画面与两间普通房材质对照 6 项、狂暴尖塔专项 44 项、愤怒领域 50 项、完整战役 177 项、房间流程 27 项通过；`--boss-look --verify` 在原生与无界面运行中通过。
- **2026-12-06**，[sloth-charge-mage](../proof/sloth-charge-mage/README.md)：原生专项 111 项、无界面专项 97 项、波次 69 项、完整战役 177 项通过。
- **区间内更新**，[wrath-cover-lanes](../proof/wrath-cover-lanes/README.md)：`tests/realm_wave_encounter_test.tscn` 在 Windows Forward+ 通过关卡检查 60 项，无界面关卡检查 54 项、完整战役 177 项、难度 A 91 项、愤怒领域 50 项通过；运料区两座坡道与平台以普通移动实走验证。

### 4.2 本次本地重跑尝试（2026-12-09，WSL，worktree `1e0a1b3a`）

```bash
godot --headless --fixed-fps 60 --path . res://tests/hades_boon_orb_spawn_test.tscn
```

- 该测试在本机 WSL 无界面环境按真实物理帧推进，运行期间同机另有并行回归套件占用 CPU，10 分钟窗口内未跑完，未取得通过或失败结论，已手动终止。本次周报的验证结论以 4.1 的 `docs/proof/` 日志为准。

## 五、问题与决策

- 本周 `docs/adr/` 无新增或修改（`git log c848b0f..origin/main -- docs/adr/` 为空），取舍记录在提交说明中：UI 沿 CrystalStyle V3（#376）→ Wave 2（#377）→ Hades 极简 HUD（#378）与三行选择器（#380、#387）路线推进；激光由持续射击改为过热赌博机制（#384）；M4/M5 元进度以 MetaProgression v1→v2 无损迁移承接（#371）。
- **已知限制**：
  1. 多份原生取证日志（愤怒、沉眠巨像、悲伤、怠惰、恐惧）退出时仍报告 7 个纹理 RID 残留，功能检查退出码为 0。
  2. `wrath_kiln_proof --verify` 在主线和本分支各有相同的 13 项旧断言失败，仅 `--boss-look --verify` 通过（[wrath-boss-kiln-look](../proof/wrath-boss-kiln-look/README.md)）。
  3. `1e0a1b3a`（#385）提交标题带 `[DO NOT MERGE]` 标记，目前已位于 `origin/main` 顶端，去向待确认。
  4. `docs/proof/m4-1`、`m4-2`、`m5-1` 至 `m5-3` 及 `crystal-hud-wave1`、`crystal-ui-wave2`、`hud-minimal`、`hades-pickers`、`hades-boon-orb-spawn`、`weapon-reassembly-laser`、`gatling-right-click-spinup` 目录目前只有 PNG 截图，无 README 日志说明。

## 六、下周计划

| 计划项 | 负责人 |
| --- | --- |
| 对 M1–M5 新系统（心尘、脉冲、共鸣、裂谷、重铸锤、皇冠、敕令、武器方面、极端措施）组织全流程真人试玩并收敛反馈 | 张琰翔 |
| 为 m4/m5 与 crystal/hades 系列只有截图的 proof 目录补 README 日志说明与复现命令 | 张琰翔 |
| 确认 `1e0a1b3a`（#385，`[DO NOT MERGE]`）的审查结论与最终去留 | 张琰翔 |
| 根据试玩反馈微调四域普通关波次、熔窑掩体与 Boss 战强度 | 何承泽 |
| 按 [TODO.md](../../TODO.md) 推进受击反馈（受击动画、枪口火光、伤害方向提示）与敌人绕侧换掩体 | 章家齐 |

## 七、个人贡献

| 成员 | 本周具体任务 | 完成产出 | 核验依据 | 下周任务 |
| --- | --- | --- | --- | --- |
| 张琰翔 | 落地 M0 武器目录与军械库、四把水晶武器与左轮重做；贯通 M1–M5 元系统（心尘/脉冲/共鸣、多门房图/商店/傲慢敕令/裂谷、30 把重铸锤、皇冠双镜/纪念物、完美敕令/武器方面/极端措施）；重构 CrystalStyle Wave 1/2、极简 HUD、三行选择器与机制词条；实现房间清空 hitstop 与水晶赐福球；重做激光过热与水晶重组视图 | `WeaponCatalog` 与 `weapons_arsenal_test`、CrownForge/武器军械库/裂谷/共鸣/锤选择器等 UI、`crystal_reassembly_util.gd`、`mechanic_glossary.gd`、`orb_spawn_resolver.gd`、`room_clear_feedback.gd`、各 proof 截图 | `Yanxiang Zhang` / `kyrie21z`；提交 `1e0a1b3a` `8466605d` `2cf2249d` `2dd0f8e2` `4e6a1f13` `d6a94dc5` `77bb553f` `1151443b` `bfd61e4b` `23082d44` `e5d6b168` `e5e61356` `5f56aab9` `6749fe51` `0b7cc256` `b9f1df3b` `6ef2eb31` `a802334b` `2964ba79` `e405feda` `894a103f` `e6a52200` `b0376faf` `e42e088b` `fcd752ff` `75f4841d` `5b168074` `86b28581` `7c7abee1` `4777b437` `584725a0` `85427534` `19e2c868` `0e67820e`；[crystal-hud-wave1](../proof/crystal-hud-wave1/01_combat_hud_sloth_full.png)、[hades-pickers](../proof/hades-pickers/02_boon_picker_hover.png)、[m5-3](../proof/m5-3/02_pride_p3_shattered_crown.png) | 组织 M1–M5 全流程真人试玩；补齐 proof 日志；确认 #385 去留 |
| 何承泽 | 重建悲伤前两关与沉歌鲸王厅、重做环形祭池；建成怠惰配重检修庭并以钟房分隔；重建恐惧第二关断桥回廊；为愤怒第 2 关补坡道熔炉场与运料区、调整波次并修正盾卫掩体行为；统一 Boss 平台熔窑光影；加入草帽蓄能法师并精简怠惰波次 | 四域普通关与 Boss 场景、运料区、草帽蓄能法师及对应专项/战役回归日志与截图 | `KADG`；提交 `3f2c7d20` `23cd487d` `dc07a026` `8ccc9943` `80172e87` `70ee22d8` `b9be1b68` `3847d5f8` `6daf89e3` `3d715622` `b73046a2` `51a0361c`；[sorrow-song-whale](../proof/sorrow-song-whale/README.md)、[sloth-counterweight-yard](../proof/sloth-counterweight-yard/README.md)、[fear-broken-crossing](../proof/fear-broken-crossing/README.md)、[sloth-charge-mage](../proof/sloth-charge-mage/README.md) | 根据试玩反馈微调四域波次、掩体与 Boss 强度 |
| 章家齐 | 本区间（`c848b0f..origin/main`）无提交 | 无新增产出 | `MRTODAYY` 在本区间无提交记录 | 按 TODO.md 推进受击反馈与敌人绕侧换掩体 |

## 附录 A：提交清单（46 次，按时间倒序）

| 提交 | 日期 | 作者 | 说明 |
| --- | --- | --- | --- |
| `1e0a1b3a` | 2026-12-08 | 张琰翔 | [DO NOT MERGE] fix(weapons): gatling low-slung carry/scale/barrel-spin and rifle compact ADS clearance (#385) |
| `8466605d` | 2026-12-08 | 张琰翔 | feat(zone,ui): Hades-style room-clear hitstop, player-facing crystal orb spawn & opening entry orb (#388) |
| `2cf2249d` | 2026-12-08 | 张琰翔 | fix(ui): center Hades pickers, align ActionBar, and trim glossary to keywords (#387) |
| `2dd0f8e2` | 2026-12-08 | 张琰翔 | feat(weapons): laser overheat gamble rework and 4-weapon crystal reassembly views (#384) |
| `4e6a1f13` | 2026-12-08 | 张琰翔 | feat(ui): Hades-style 3-row pickers and on-demand mechanic glossary (#380) |
| `d6a94dc5` | 2026-12-07 | 张琰翔 | fix(ui): honor stagnant_pulse lock and laser_refractor standalone cooldown in AbilitySlot (#379) |
| `77bb553f` | 2026-12-07 | 张琰翔 | feat(ui): Hades-style minimal bottom HUD and dynamic unlabeled micro-tray (#378) |
| `1151443b` | 2026-12-07 | 张琰翔 | feat(ui): unify out-of-combat pickers, menus, codex & hub boundaries on CrystalStyle (Wave 2) (#377) |
| `bfd61e4b` | 2026-12-07 | 张琰翔 | feat(ui): V3 matte obsidian Crystal base and in-combat HUD overhaul (Wave 1) (#376) |
| `23082d44` | 2026-12-07 | 张琰翔 | feat(m5-3): Extreme Measures 1-4 realm bosses & Pride Phase 3 Shattered Crown (#375) |
| `e5d6b168` | 2026-12-07 | 张琰翔 | feat(m5-2): 5 weapons x 3 aspects (15 aspects), matte obsidian WeaponArmory UI, crystal materials & VFX (#374) |
| `e5e61356` | 2026-12-07 | 张琰翔 | feat(m5-1): Edicts of Perfection (Heat 1-16), 5-weapon 16-tier bounty ledger, StasisHub altar & matte obsidian UI (#373) |
| `5f56aab9` | 2026-12-07 | 张琰翔 | feat(m4-2): 8 Mind Anchor Keepsakes, 3-star progression, StasisHub cabinet, boss portable box, and guaranteed door wiring (#372) |
| `6749fe51` | 2026-12-07 | 张琰翔 | feat(m4-1): Crown 8-row dual mirror, MetaProgression v1->v2 lossless migration, and Ultra-1 CrownForge UI (#371) |
| `0b7cc256` | 2026-12-07 | 张琰翔 | feat(m3-2): implement 18 ballistic Cognitive Reforge Hammers, crystal VFX, and regression suite (#370) |
| `b9f1df3b` | 2026-12-07 | 张琰翔 | feat(m3-3): implement 12 Obsidian Gatling and Prism Laser cognitive reforge hammers (#369) |
| `6ef2eb31` | 2026-12-07 | 张琰翔 | feat(m3-1): add Cognitive Reforge Hammer catalog, door/shop wiring, HammerPicker UI, and weapon strategy hooks (#368) |
| `a802334b` | 2026-12-07 | 张琰翔 | feat(m2-4): add Subconscious Rift portal, 8x8 Chaos curses/blessings engine, and Ultra-1 crystal sanctuary UI (#367) |
| `2964ba79` | 2026-12-07 | 张琰翔 | feat(m2-3): add Pride crown neutral edicts (12 cards, exclusive pool, PRIDE door wiring) (#366) |
| `e405feda` | 2026-12-07 | 张琰翔 | feat(m2-2): add Crown Supply Shop room and Shielded Elite Miniboss trials (#365) |
| `894a103f` | 2026-12-07 | 张琰翔 | feat(m2-1): add RealmStage multi-door exits and RunDirector 5-6 room progression graph (#364) |
| `e6a52200` | 2026-12-07 | 张琰翔 | feat(m1-2): add Mind Resonance Pom upgrade system, ResonancePicker UI, and RESONANCE room reward wiring (#363) |
| `b0376faf` | 2026-12-07 | 张琰翔 | fix(boons): address M1-1 review P1s (pitch aim, fear weakpoint crit, sloth clock cleanup, sorrow point-blank clear) (#362) |
| `e42e088b` | 2026-12-07 | 张琰翔 | feat(boons): add PULSE 4th core slot (C-key), 4 sin pulse cards, and DualBoonManager fix (#361) |
| `fcd752ff` | 2026-12-07 | 张琰翔 | feat(m1-3): add Mind Dust in-run soft currency loop and HUD badge (#360) |
| `51a0361c` | 2026-12-06 | 何承泽 | 加入草帽蓄能法师并精简怠惰战斗波次 (#359) |
| `b73046a2` | 2026-12-06 | 何承泽 | Match Wrath boss platform lighting and paving to the kiln (#357) |
| `75f4841d` | 2026-12-05 | 张琰翔 | fix(weapons): wire fan-hammer audio, spin-up move scale, and level special multipliers (#355) |
| `5b168074` | 2026-12-05 | 张琰翔 | art(weapons): rework four Crystal weapons with Judge shotgun and dual-anchor FP grips (#354) |
| `86b28581` | 2026-12-05 | 张琰翔 | feat(weapons): add M4 weapon .tres configs, procedural gun audio, and arsenal integration test (#353) |
| `7c7abee1` | 2026-12-05 | 张琰翔 | feat(rig,tools): add LeftGrip dual-anchor rig, FP reference exporter, and editable .blend Crystal weapon pipeline (#352) |
| `4777b437` | 2026-12-05 | 张琰翔 | feat(weapons): rework obsidian revolver and add fan-hammer, spin-up, beam, and level scaling (#351) |
| `584725a0` | 2026-12-05 | 张琰翔 | feat(hub): add Hades-style weapon armory UI and Player.equip_weapon (#350) |
| `3d715622` | 2026-12-05 | 何承泽 | 重做恐惧第二关短断桥与桥下幽灵 (#347) |
| `6daf89e3` | 2026-12-05 | 何承泽 | Merge pull request #346 from kyrie21z/art/sloth-clockhouse |
| `85427534` | 2026-12-05 | 张琰翔 | feat(weapons): add M0 WeaponCatalog, MetaProgressionStore weapon persistence, and WeaponData contract (#349) |
| `19e2c868` | 2026-12-05 | 张琰翔 | feat(weapons): add four Crystal weapon view assets (#348) |
| `3847d5f8` | 2026-12-05 | 何承泽 | Divide the Sloth counterweight yard with a clockhouse |
| `b9be1b68` | 2026-12-05 | 何承泽 | Build the Sloth counterweight yard and two-wave encounter (#343) |
| `70ee22d8` | 2026-12-05 | 何承泽 | 重做悲伤第二关的环形祭池和烛龛掩体 (#341) |
| `80172e87` | 2026-12-03 | 何承泽 | 重建悲伤前两关的送别水庭与沉没回廊 (#339) |
| `8ccc9943` | 2026-12-03 | 何承泽 | 重建悲伤 Boss 沉歌鲸与淹水王厅 (#337) |
| `dc07a026` | 2026-12-03 | 何承泽 | fix(wrath): keep kiln shield guards moving behind cover (#335) |
| `23cd487d` | 2026-12-03 | 何承泽 | feat(wrath): increase only the second room's wave counts (#333) |
| `3f2c7d20` | 2026-12-02 | 何承泽 | feat(wrath): build ramps and a working furnace yard (#330) |
| `0e67820e` | 2026-12-02 | 张琰翔 | test(sloth): remove duplicate enemy_killed signal in sloth_boon_traits_test (#331) |
