# 素材登记

## 标题页 · 四境裂晶（2026-12-25，#521）

字标由团队使用 ChatGPT 内置图像生成工具辅助制作。头像为团队提供并选定的项目美术原图。两者均沿用项目许可，未引入外部字体或其他游戏资源。[原生画面与测试](proof/title-four-crystals/README.md)

| 文件 | 来源与用途 | SHA-256 |
| --- | --- | --- |
| `assets/ui/title/logo_mindfreak.png` | 依据团队选定的 B 版海报生成的单行透明字标，2172×724。保留 M 的红晶、D 的紫晶、R 的蓝鳍和 K 的金刻度。 | `36fb74c33ee3c52afdb62b98814de7171672a2ed7b7a8dea0564d30fe7ab1450` |
| `assets/ui/title/crowned_self.png` | 金冠白晶头像原图，1024×1024，保留深色斜切口。仅作标题上方的独立徽记，导入尺寸上限 512。 | `b766b5408b940ad360aeff0a7cdf11e7b885bf5486aa079f5c1d5463716efe94` |

`assets/ui/title/wordmark.tres` 取字标的有效区域，`ui/title_screen/crown_mark.gdshader` 在显示时隐去头像的深色底。旧版字标的生成记录保留在下方。

## 恐惧 Boss 房 · 蚀月审判庭（2026-12-21，#507）

`environments/fear/tribunal.gd` 在原有古堡结构上生成执剑石像、旁听席、吊冠、桥面镶纹和深井。侧窗、月蚀和井底星云由 `tribunal_glass.gdshader` 与 `tribunal_abyss.gdshader` 绘制。复用项目的石材、金属、幽灵和灯光。新增程序化几何、着色器与 [Godot 原生截图](proof/fear-tribunal/README.md) 均为项目原创，沿用仓库许可，没有引入第三方素材。

## 愤怒第二关 · 炉喉台（2026-12-19，#500）

吊车、钢坯、轨道转盘、护板、泄流口、桥梁、立炉与外围铸造厂由 `terrace_ironwork.gd` 和 `furnace_terraces.gd` 在项目内生成。熔流复用熔窑的网格构造与熔岩材质，金属复用矿物法线。炉膛火光使用自写的 `wrath_terrace_fire.gdshader`。这些模型、着色器与 [Godot 原生截图](proof/wrath-terrace-relief/README.md) 沿用仓库许可，无外部素材。

## 扇幕广域弹迹（2026-12-17，#490）

碎晶霰弹枪的扇形弹迹复用项目已有的三片交叉网格与弹道着色器。项目内生成的[逐帧对照与关卡截图](proof/shotgun-fan/README.md)沿用仓库许可，未引入外部素材。

## 武器混合音效 CC0 干瞬态采样与零延迟命中音效（2026-12-16）

用于 `weapons/procedural_audio.gd` 五把主武器立体声混合枪声与机械动作回弹层（全部剪裁为 0 ms 对齐、44.1 kHz 16-bit PCM 干瞬态，完整溯源与许可说明见 `docs/licenses/cc0-firearm-transients.txt`）：

- **枪口干瞬态**（`assets/audio/transients/ballistic_*.wav`，共 4 条，来源 OpenGameArt *The Free Firearm Sound Library* `ak47.ogg`，作者 Ben Jaszczak / Brian Nelson / Kevin Heras / Matthew Nanney，`https://opengameart.org/content/the-free-firearm-sound-library`，许可 **CC0 1.0 Universal**）：
  `ballistic_pistol.wav`、`ballistic_rifle.wav`、`ballistic_shotgun.wav`、`ballistic_gatling.wav`。
- **枪机与机械动作瞬态**（`assets/audio/transients/mech_*.wav`，共 3 条，许可 **CC0 1.0 Universal**）：
  - `mech_slide.wav`、`mech_bolt.wav`：来源 OpenGameArt *Gun Reload Sound Effects*（`clipload1.wav`、`singlebullet1.wav`），作者 BMacZero (Brian MacIntosh)，`https://opengameart.org/content/gun-reload-sound-effects`。
  - `mech_pump.wav`：来源 OpenGameArt *Gun Reload Sounds*（`shotguncock_0.wav`），作者 SpringySpringo，`https://opengameart.org/content/gun-reload-sounds`。
- **零延迟立体声命中反馈音效**（由本项目原创程序合成导出，沿用仓库许可）：
  `assets/audio/hit_body.ogg`、`assets/audio/hit_head.ogg`。

## 心魔专属水晶天赋球、强化果实与商店水晶道具（2026-12-16）

由本项目原创无头 Blender 5.2 确定性建模与 Cycles AgX 烘焙脚本 `tools/gen_crystal_orbs.py` 生成，采用硬切面低多面晶石 + 暗黑曜石 + 拉丝古金嵌骨 PBR 材质语言，全部为项目原创几何与材质，沿用仓库许可（零外部素材、零 AI 生图）：

- **3D 水晶模型**（`assets/models/orbs/*.glb`，共 9 件）：
  - 五心魔专属水晶天赋球：`orb_sloth.glb`（怠惰·倾斜水晶沙漏与暗金星环）、`orb_fear.glb`（恐惧·深紫竖瞳菱形警眼与双片暗金眼睑弧）、`orb_wrath.glb`（愤怒·炽红爆裂水晶戟棘与裂痕束环）、`orb_sorrow.glb`（悲伤·冰海蓝泪滴主晶与同心水纹涟漪环）、`orb_pride.glb`（傲慢·耀金晶核与 6 峰切割水晶皇冠）；
  - 强化果实与商店水晶道具：`orb_resonance_fruit.glb`（强化果实·侧裂发光晶籽水晶石榴）、`orb_hammer.glb`（重铸锤·黑曜石与琥珀晶楔锻锤）、`orb_vitality.glb`（生命上限·切割红晶心核容器）、`orb_heal.glb`（生命恢复·清透青晶露瓶）；商店重抽骰子直接复用 `assets/models/items/door_die.glb`。
- **256×256 透明底 3D PBR 烘焙 2D 图标**（`assets/ui/icons/orb_*.png`，共 9 枚）：
  `orb_sloth.png`、`orb_fear.png`、`orb_wrath.png`、`orb_sorrow.png`、`orb_pride.png`、`orb_resonance_fruit.png`、`orb_hammer.png`、`orb_vitality.png`、`orb_heal.png`。

## 历史版本 · 无头 Blender 5.2 低面晶体标题字标（2026-12-16）

由本项目原创无头 Blender 5.2 确定性建模与 Cycles AgX 烘焙脚本 `tools/gen_crystal_title_logo.py` 生成，与封面右侧亮白低面切面 3D 晶体主角同源材质语言，全部为项目原创几何与着色器，沿用仓库许可：

- `assets/ui/title/logo_mindfreak.png`：`1600×420` 透明底低面冷白晶体 `MIND FREAK` 标题字标（Voronoi 细黑晶缝 + 45° 银白硬斜角 + 黑曜石侧厚 + 晶体无壳弹头击穿微缺口与紧束晶屑）。

## 3D 实体建模货币属性与皇冠双态圣镜 PBR 立体图标（2026-12-16）

由本项目原创无头 Blender 5.2 确定性建模与 Cycles AgX PBR 摄影棚烘焙脚本 `tools/gen_crystal_icons.py` 一套资产两用生成，全部为项目原创几何与材质，沿用仓库许可（零外部素材、零矢量图标）：

- **3D 可复用模型**（`assets/models/items/*.glb`，共 24 件）：
  `will_shard.glb`、`reality_anchor.glb`、`mind_dust.glb`、`reroll_die.glb`、`door_die.glb`、`vitality_heart.glb`、`shield_prism.glb`、`dash_wing.glb`、`mirror_first_edge.glb`、`mirror_scar_resonance.glb`、`mirror_resolve.glb`、`mirror_breathing_mend.glb`、`mirror_defiance.glb`、`mirror_stubborn_ember.glb`、`mirror_reflex.glb`、`mirror_unbalanced_counter.glb`、`mirror_focus.glb`、`mirror_emotion_confluence.glb`、`mirror_order_ration.glb`、`mirror_renunciation.glb`、`mirror_edict_selection.glb`、`mirror_twin_resonance.glb`、`mirror_reroll.glb`、`mirror_reroute_authority.glb`。
- **256×256 透明底 3D PBR 烘焙 2D 图标**（`assets/ui/icons/*.png`，共 24 枚）：
  - 核心货币与属性（8 枚）：`will_shard.png`、`reality_anchor.png`、`mind_dust.png`、`reroll_die.png`、`door_die.png`、`vitality_heart.png`、`shield_prism.png`、`dash_wing.png`。
  - 皇冠双态圣镜 R1–R8 白金 A 面与琥珀 B 面天赋（16 枚）：`mirror_first_edge.png`、`mirror_scar_resonance.png`、`mirror_resolve.png`、`mirror_breathing_mend.png`、`mirror_defiance.png`、`mirror_stubborn_ember.png`、`mirror_reflex.png`、`mirror_unbalanced_counter.png`、`mirror_focus.png`、`mirror_emotion_confluence.png`、`mirror_order_ration.png`、`mirror_renunciation.png`、`mirror_edict_selection.png`、`mirror_twin_resonance.png`、`mirror_reroll.png`、`mirror_reroute_authority.png`。

## 全局内嵌开源字体（2026-12-16）

- `assets/fonts/NotoSansSC-VF.otf`：Google / Adobe 官方开源思源黑体简体中文可变字体（Noto Sans SC Variable OTF Subset，来源 `https://github.com/notofonts/noto-cjk/tree/main/Sans/Variable/OTF/Subset`），许可为 **SIL Open Font License 1.1**（随附 `assets/fonts/OFL-NotoSansSC.txt`），覆盖 `wght` 100–900 全字重，用于全局中文与标题/正文渲染及等宽字体中文回退。
- `assets/fonts/JetBrainsMono-VF.ttf`：JetBrains 官方开源等宽可变字体（来源 `https://github.com/google/fonts/tree/main/ofl/jetbrainsmono`），许可为 **SIL Open Font License 1.1**（随附 `assets/fonts/OFL-JetBrainsMono.txt`），覆盖 `wght` 100–800 全字重，配合内嵌 `NotoSansSC-VF.otf` 回退用于等宽数字、HUD 数值与技术标签。

## 沉没回廊扩建（2026-12-13）

`environments/sorrow/procession_court.gd` 和 `memorial_details.gd` 生成花窗拱门、灯串、错层石廊、坡道、柱列和碑屏。雨滴与水面着色器共用 `rain_layout.gdshaderinc` 的落点网格。均为项目原创，沿用仓库许可。[实机与路线验证](proof/sorrow-grand-archive/README.md)

悲伤两间普通房的[传送门通道对照图](proof/sorrow-exit-clearance/README.md)由本项目 Godot 4.7.2 原生渲染，沿用仓库许可。

## 怠惰配重长庭（2026-12-13）

`environments/sloth/long_court.gd` 与 `meridian.gd` 的新增几何包含错层高廊、掩体、分段石拱、悬坠及地面刻线。沿用项目原创白石、黄铜与珐琅材质，许可同仓库。[正式场景和验证](proof/sloth-escapement/README.md)

## 怠惰日晷与悬沙配重（2026-12-13）

`environments/sloth/meridian.gd` 生成珐琅钟盘、日翼、悬沙漏、垂旗、石面徽记和地面镶嵌，`meridian.gdshader` 区分黄铜、珐琅与发光刻线。均为项目原创，沿用仓库许可。[Godot 原生前后对照与验证](proof/sloth-meridian/README.md)

## 悲伤雨后水庭与沉没回廊（2026-12-13）

`environments/sorrow/memorial_details.gd` 生成送别钟、塔尖、垂幔、花窗、残拱、纪念碑嵌纹和莲灯。`memorial_finish.gdshader` 负责玻璃、金属和漂浮细节，`flooded_sky.gdshader` 提供普通关的雨后天光。均为项目原创，沿用仓库许可。[Godot 原生前后对照与验证](proof/sorrow-rain-courts/README.md)

## 愤怒两关铁作与炉烟（2026-12-13）

`environments/wrath/kiln_ironwork.gd` 以组合几何生成悬吊炉心、瓷板扣件、轨座、风口、吊轮、立炉管束与烟囱。沿用并细化 `assets/materials/wrath_kiln_glaze.gdshader` 的釉裂和积灰，`assets/materials/wrath_stack_ash.gdshader` 用程序噪声表现炉烟。模型与着色器均为项目原创，沿用仓库许可。[同机位原生截图和验证](proof/wrath-furnace-terraces/README.md)

## 愤怒炉喉台（2026-12-11）

`environments/wrath/furnace_terraces.gd` 生成熔渣渠、吊装机、干石桥、坡台、砖拱、铸造辊与分段炉口。立炉和熔渣渠使用项目原创几何及既有熔窑石材、岩浆材质和光影预设。新增几何与原生截图沿用仓库许可。[实机和验证](proof/wrath-furnace-terraces/README.md)

## 怠惰草帽蓄能法师

`sloth_charge_mage_visual.gd` 复用怠惰小兵的晶体人体、骨骼、金黄色材质与碎裂效果。草编帽、短披肩、腰带和法杖为项目原创程序化几何，随骨骼动作。`sloth_charge_mage.gd` 生成发光核心和六段倒计时，出手复用敲钟音效。程序几何、材质和原生截图沿用仓库许可。[原生画面与验证](proof/sloth-charge-mage/README.md)

## 愤怒 Boss 战台的熔窑光影（2026-12-06）

`WrathRealm` 与 `BossValley` 共用前两关的石材表面、地面嵌纹、天光和熔窑照明。复用已登记的程序化材质与光学配置，沿用仓库许可。[同机位截图与验证](proof/wrath-boss-kiln-look/README.md)

## 怠惰第二关配重检修庭（2026-12-05）

`environments/sloth/sloth_worksite.gd` 生成检修坡道、八边形石质配重、铆钉、旧金包边、手轮和吊架。使用项目原有石材与金属材质，程序几何与 Godot 原生截图沿用仓库许可。[实机对照与验证](proof/sloth-counterweight-yard/README.md)

同一脚本新增分隔前后场的钟房，生成石砌主体、双面表盘、坡屋顶和两翼百叶。程序几何及材质沿用仓库许可。[钟房实机图与绕行验证](proof/sloth-clockhouse/README.md)

## 悲伤第二关的环形祭池（2026-12-05）

`environments/sorrow/procession_court.gd` 生成弧廊、可作为掩体的烛龛石屏、倒伏铜钟、小拱和浮在水线上的纸灯。几何、碰撞和材质由项目代码及原有资源构造，沿用仓库许可。[实机对照与路线验证](proof/sorrow-annular-walk/README.md)

## 悲伤普通关的送别遗迹（2026-12-03）

`environments/sorrow/procession_court.gd` 生成低首石像、空座、烛龛、残帷、空舟、塌桥和干廊。几何由项目原创代码构造，复用悲伤石材和水面的着色器，沿用仓库许可。原生实机截图由 Godot 4.7.2 输出。[截图与验证](proof/sorrow-procession/README.md)

## 沉歌鲸与淹水王厅（2026-12-03）

`sorrow_monolith_visual.gd` 与 `whale_hide.gdshader` 生成鲸身、半阖的眼睑、珠白斑、银纹和喉部鸣纹，背脊复用项目晶体材质。`whale_basin.gd` 生成水庭、截开的王厅、残拱、崩塌岩层及空王座。四处避浪台分别取形于横卧柱身、扇形残阶、涡卷柱头和开裂的拼花地坪。水上漂浮的残窗、铜盆、碎砖和柱节均为程序建模。水面、雪片和碎裂效果由 Godot 生成。模型与材质沿用仓库许可。[原生截图与验证](proof/sorrow-song-whale/README.md)

`sorrow_crest.gdshader` 驱动原生网格中的卷浪和浪沫，`breach_warning.gdshader` 由破水计时器驱动红圈。着色器沿用仓库许可，破水声复用项目水声。

## 愤怒第二关炉芯与侧翼掩体（2026-12-02）

错位炉芯、墩柱、挡板和嵌地灯由项目代码生成，沿用现有裂瓷、炉渣与铁件材质及仓库许可。三张证明图来自 Godot 4.7.2 原生运行，仅转为 JPEG。图像哈希见同目录 `screenshots.sha256`。[实机图与功能验证](proof/wrath-cover-lanes/README.md)

`environments/wrath/kiln_workyard.gd` 生成双向运料坡、装卸台、倾倒渣斗、地轨、冷却格栅和火盆，坡面复用圣殿耐火石材着色器。`assets/materials/wrath_workyard_flame.gdshader` 生成火苗。代码与程序化模型沿用仓库许可。中场、运料坡和装卸台三张图由 Godot 4.7.2 Windows Forward+ 拍摄，仅转为 JPEG，哈希追加到同一登记文件。

## 怠惰 Boss 黄晶胸钟（2026-11-29）

`sloth_colossus_visual.gd` 构造半跪石身、黄晶肩甲与护具、四片开合胸甲、胸钟、指针、齿轮和摆锤。`colossus_stone.gdshader` 生成石材表面风化和细裂纹。黄晶护甲使用项目已有的水晶光学材质，死亡沿用原有晶体碎裂资源。设计草图供造型参考，入库模型与着色器为项目原创并沿用仓库许可。[实机截图与验证](proof/sloth-colossus-clock/README.md)

## 悬晶浑仪裂门着色器与程序化合批结构（2026-12-09）

`assets/shaders/obsidian_astrolabe_veil.gdshader` 与 `zone/door/obsidian_astrolabe_portal.gd` 为本项目原创程序化黑曜石视差折光着色器与合批多边形门体组件：复用 `MonumentOptics` 圣殿石 PBR 贴图与 `obsidian_crystal.gdshader`，采用按材质合批的 `ArrayMesh` 缓存（单门 `<= 11` 个 `MeshInstance3D`）驱动战斗房多分支出口门、`StasisHub` 出发门与 `RiftPortal` 地面裂隙水平视差镜面；支持开启态（双环缓慢反旋转 + 深渊八角视差折光核）、选中态（共振加速）与封锁态（停转归正 + 哑光玄武岩虹膜闭合）平滑切换。取证为 Godot 4.7.2 Forward+ `AgX` 原生实机画面，沿用仓库许可。[原生画面与验证](proof/obsidian-astrolabe-portal/README.md)

## 愤怒 Boss 裂瓷陀螺（2026-11-28）

`wrath_spire_visual.gd` 构造六块裂瓷甲、分段黑铁尖轴、四个弹出式枪舱和火焰轮廓。`spire_surface.gdshader` 生成裂瓷、焦痕和底座火焰喷漆，`spire_flame.gdshader` 驱动外圈火苗。程序枪声和死亡红晶碎片复用项目已有资源。2026-11-29 为内芯、甲片镶嵌和外沿接缝的短晶刺和碎晶增加红晶切面，复用愤怒普通敌人的红晶着色器和静态亮度。模型与着色器沿用仓库许可。概念图用于确定造型和动作，实机截图由 Godot 4.7.2 生成。[原生画面与验证](proof/wrath-spire-armor/README.md)

## Ultra-1 雕刻圣殿石与四域天空光学基线（2026-11-28）

`assets/materials/mind_monument_stone.gdshader`、`assets/materials/mind_realm_sky.gdshader` 与 `environments/monument_optics.gd` 为本项目原创程序化 PBR 着色器与共享光学模块：使用 Godot 原生 `FastNoiseLite` 确定性固定种子烘焙 512px 无缝矿石法线/高度/矿脉贴图（无外部图片入库），提供 5 步 POM 视差砖缝、盒面自动凹刻建筑线脚边框、砖缝锚定折线脆裂与微晶闪点；四域与 `StasisHub` 统一至 `AgX` 色调映射、真实天空 IBL、房间级 `ReflectionProbe` 与体积光束。取证为 Godot 4.7.2 原生画面，沿用仓库许可。[原生画面与验证](proof/ultra1-visual-baseline/README.md)

## 天赋球黑曜石切面壳与切面水晶内芯（2026-11-25）

`objects/talent_orb/orb_shell.glb`（69 件闭合平直切面黑曜石甲片/凹腔/镶嵌条）与 `objects/talent_orb/orb_core.glb`（8 件切面晶核与环绕晶刃）由本项目原创 Blender 5.2 确定性脚本 `tools/talent_orb/generate.py` 生成；`assets/materials/talent_orb_shell.gdshader` 复用 `crystal_optics.gdshaderinc`，内芯、地面八角光环与悬浮晶屑复用项目既有 `psyche_shard_crystal.gdshader`、`psyche_shard_halo.gdshader` 与 `PsycheShardMesh.splinter_mesh()`。取证为 Godot 4.7.2 原生画面，沿用仓库许可。[原生画面与验证](proof/talent-orb/README.md)

## 怠惰悬钟庭院机械与石材（2026-11-25）

钟壳、齿轮、链节、配重、钟楼和浮廊由 `environments/sloth/sloth_clockwork.gd` 构造。地面断齿轮、吊装石梁和断桥由 `environments/sloth/sloth_worksite.gd` 构造。旧金纹样、石材拼缝和铺地刻纹使用项目自身的材质及着色器，云海沿用项目既有程序着色器。取证为 Godot 原生画面，素材沿用仓库许可。[原生画面与验证](proof/sloth-last-tick/README.md)

## 恐惧紫色城堡内殿（2026-11-25）

拱顶、桥下地窖、石阶、彩窗与其他建筑构件均由 `environments/fear/sanctum.gd` 和原创石材、彩窗着色器生成。用户图片用作室内光影和布局参考。取证使用 Godot 4.7.2 正式场景的玩家相机，沿用仓库许可。[实机画面与验证](proof/fear-violet-castle/README.md)

第二关的断拱、残桥、斗篷幽灵及进深配件复用项目原有程序化几何、材质和巡飞逻辑，沿用仓库许可。[断桥与桥下幽灵](proof/fear-broken-crossing/README.md)

## 愤怒与悲伤的战场细节（2026-11-23）

岩浆坑、坑缘、裂瓷石柱和镜潭残垣使用项目原创程序化网格，复用已有熔岩、瓷釉和湿石材质，沿用仓库许可。[实机图与验证](proof/arena-floor-details/README.md)

## 悲伤沉没回廊（2026-11-22）

拱廊、断桥、远塔、石材、阴云和溢流均为项目原创程序化网格和着色器，沿用仓库许可。关内浅水仍使用现有反射与涟漪系统。对照图由正式关卡的玩家相机拍摄。[实机与验证](proof/sorrow-flooded-court/README.md)

## 愤怒熔窑、守卫装备与《熔城晚报》（2026-11-20）

炉口、带截面的熔流、四面兽皮方塔、三种守卫服装和武器均使用项目原创几何与材质。兽皮参考了用户提供图像中的披挂方式。读报者的报头、窑炉小插画和排版由项目生成，撕裂与挥拳沿用项目晶体角色骨架。新增源文件沿用仓库许可。图像为实际 Godot 画面。[场景、守卫与读报者实机记录](proof/wrath-cracked-kiln/foundry/README.md)

## 愤怒「裂瓷熔窑」与蓄压者（2026-11-19）

窑壳、倾斜悬板、地表裂瓷材质和分段盾板均由项目代码构造。蓄压者复用原有晶体身体及动作。四组成对图片来自 Godot 原生运行，保存为 JPEG。设计参考只用于建筑构图和色彩，不含第三方运行素材。[实机对照与验证](proof/wrath-cracked-kiln/README.md)

## 怠惰悬钟庭院与凝胶异形（2026-11-18，#226）

悬钟、断拱、远处钟楼、法杖及黏液球均由项目内代码生成。凝胶异形复用已登记的红晶体骨骼，采用独立材料、骨骼姿态和凸起几何。披风、锚环和开壳结构复用项目原有 SlothVisual。天空和石板沿用已登记的怠惰着色器。取证图来自 Godot 4.7.2 原生运行，保存为 JPEG，原生画面未重绘。来源和逐文件 SHA256 见 [验证记录](proof/sloth-sanctum-combat/README.md)。

迟滞者的黑布、细金线和金色晶体身体使用游戏内实例材质。施法时的微光沿用现有披风着色器的施法光色参数。金黄色胶池的地表网格、落点预警和流动高光由项目内代码与 `sloth_resin_pool.gdshader` 生成。实机图见同一验证目录。

锚定者钟阵和退缩者双层扩散波由 `sloth_time_field.gdshader` 绘制在现有地形上。减速期间的屏幕边缘刻度使用项目自制的 `sloth_stasis.gdshader`。截图来自同一原生验证场景。

## 恐惧卡顿优化取证（2026-11-16，#219）

`docs/proof/fear-hitches/wisp-warning.jpg`为本项目Godot4.7.2原生`fear_reaper_test.tscn`截图，展示预建演员激活后仍保留原张嘴表情。仅PNG转JPEG，没有重绘或生成式替换；SHA256与字节数见同目录`validation.json`。性能改动复用已登记的模型、材质和声音，没有增加第三方素材。

## 恐惧幽魂表情精细化（2026-11-16，#216）

`actors/enemy/fear/wisp_visual.gd`、`wisp_shroud.gdshader`、`wisp_tongue.gdshader` 为本项目原创程序模型与动画：圆顶衣身、嘴缘、内嵌獠牙、连续卷舌、眼球与瞳孔。用户提供两张幽灵参考仅用于平时到张嘴的表情方向，参考图片未入库，没有下载第三方模型/纹理/音频。

`docs/proof/fear-morph/` 的4张JPEG和1份GIF来自Godot4.7.2真实玩家相机；JPEG由原生PNG编码，GIF由同一视角11张原生变形帧缩小为640×360并往返播放，无重绘。源码、图片、动图和日志的SHA-256及字节数见同目录 `validation.json`。

## 恐惧引魂者与紫色追魂（2026-11-15，#213）

`actors/enemy/fear/reaper_visual.gd` 复用本项目既有 `SlothVisual` 破损斗篷、兜帽及已登记晶体身体，使用原创暗紫配色和由程序几何构成的曲刃镰刀；`fear_wisp.gd` 使用共享基础网格生成紫色半透明追魂、淡色眼睛与尾片。音效复用已登记的 `FearSoundBank.fear_lock`。没有下载、移入旧工程素材或引用外部录音。

`docs/proof/fear-reaper/` 的3张JPEG来自Godot 4.7.2正式恐惧房间的真实玩家相机，仅将原生PNG转为JPEG，没有重绘。源码、图片和验证日志的逐文件SHA-256及字节数见同目录 `validation.json`。

## 恐惧第二关两翼（2026-12-15，#434）

`environments/fear/realm.gd` 和 `vault_finishing.gd` 以原创程序几何制作八角平台、分层管风琴、月轮刻度、吊晶和掩体，复用现有石材和金属材质。`environments/fear/eclipse.gdshader` 以数学函数绘制月牙、暗面和辉光。未引入外部素材。代码和 [Godot 原生对照图](proof/fear-transept/README.md) 沿用仓库许可。

## 恐惧双厅与悬钟前庭（2026-12-14，#419）

`environments/fear/vault_finishing.gd`、`sanctum.gd`、`realm.gd` 和 `castle_glass.gdshader` 以项目原有石材、黑曜石材质与原创程序几何构建紫晶眼灯、空心悬钟、彩窗花饰、烛台、垂旗、柱廊、石龛与架空通路。未引入外部模型、贴图或音频。代码与 [Godot 原生截图及验证记录](proof/fear-eclipse/README.md) 沿用项目许可。

## 恐惧白色圣殿与高空幽魂（2026-11-15，#211）

`environments/fear/sanctum.gd` 通过 Godot 基础网格和原创程序几何生成柱廊、断墙、巨眼、侧台及6只漂浮幽魂，使用本项目原创材质与静态天空着色器。无下载模型、纹理、采样、字体或旧工程素材。源码及取证文件的 SHA-256 记录在 `docs/proof/fear-sanctum/validation.json`。

同目录的 `fear_1.jpg`、`fear_2.jpg`、`fear_boss.jpg`、`fear_balcony.jpg` 为 Godot 4.7.2 原生运行截图，使用本项目已有角色、武器、HUD及上述程序环境；`gate-open.jpg` 展示实际F过门流程。仅将原生PNG编码为JPEG，无重绘或生成式替换。图像和日志逐文件哈希、尺寸与验证限制见该目录记录。

## 恐惧试玩修复取证（2026-11-11）

`docs/proof/fear-playtest/exit-guide.jpg`、`gate-open.jpg`、`fatal-fall.jpg` 来自本项目 Godot 4.7.2 原生测试 `tests/fear_playtest_test.tscn`，使用现有模型、材质和字体，分别展示出口指引、F交互及坠落死亡面板。仅将本次PNG转存JPEG，没有重绘或生成式替换；逐图SHA-256与字节数见同目录`validation.json`。门框与门面由原有BoxMesh/QuadMesh及本项目程序材质构造，没有新增第三方运行素材、下载资源、配音或旧工程素材。

每个进入仓库的第三方文件都要登记在这里。**如果新增模型素材没有标注来源与许可，一律按项目自建模型处理（默认项目自有/CC0，不因未登记而阻断 PR）。**原始压缩包和完整下载放在仓库外的
`../third_party_sources/`（含 `SHA256SUMS`），不提交到 Git。只拷游戏实际用到的文件。

引擎是 Godot 4.7.2。导入格式优先 glTF / `.glb`（已入库的 `.gltf` 同属 glTF）。整包二进制不进仓库。

**政策：** MVP 必须优先使用下面列出的素材包。未列入清单的素材，须先经美术（Art）和 PM 批准，才能下载或入库。未更新本文时，不另开一套美术管线。

MVP MUST prioritize these listed packs; any non-listed assets need Art + PM approval first.

## 风格

Low-poly / Toon。写实军事风和体素风不进入 MVP。配色、剪影和可读性锁在 [STYLE.md](STYLE.md)。许可证默认 CC0 / 公有领域。清单里写明的例外只有 Kenney Starter Kit FPS 的代码（MIT，素材仍是 CC0）。其他许可证或清单外的包，先经 Art + PM 批准，再写回本文。

## MVP 优先清单

| 角色 | 素材包 | 许可证 | 页面 | 用途 |
| --- | --- | --- | --- | --- |
| primary | Quaternius — Toon Shooter Game Kit | CC0 | https://poly.pizza/bundle/Toon-Shooter-Game-Kit-qraiSXoAru | 角色、敌人、武器、掩体。同一包的作者页是 https://quaternius.com/packs/toonshootergamekit.html ；已入库文件从作者页抽取。 |
| primary | Quaternius — Downtown City MegaKit | CC0 | https://quaternius.com/packs/downtowncitymegakit.html | 占点用的模块化城市建筑。只把需要的模块抽进本项目。Quaternius 的引擎工程结构不整份搬进来。 |
| primary | Kenney — Blaster Kit | CC0 | https://kenney-assets.itch.io/blaster-kit | 武器。 |
| primary | Kenney — Starter Kit FPS | 代码 MIT，素材 CC0 | https://github.com/KenneyNL/Starter-Kit-FPS | 只作对照。Starter 工程不整份放进本仓库。 |
| secondary | Poly Haven | CC0 | https://polyhaven.com/ | HDRI、天空，以及有限的 PBR 地面。写实角色不和 Toon 套件混用。 |
| secondary | itch.io | 仅 CC0，且须 Low-poly / Toon | https://itch.io/ | 只补主清单的缺口。具体包仍须 Art + PM 批准并写回本文后才能入库。 |
| defer | Mixamo | MVP 不使用 | https://www.mixamo.com/ | 动画已在 Quaternius 包内。MVP 推迟。 |
| defer | Sketchfab | 逐个核对，风险高 | https://sketchfab.com/ | MVP 推迟。每个资源的许可证单独看。 |

## 流派与完美打击的可读性（历史身份方案）

给 AC-06 / AC-08 的图标，以及完美打击的闪光。效果数值仍 Design-TBD。

| 对象 | 读法 |
| --- | --- |
| 狂战士（Berserker） | 红 + 斧头剪影 |
| 军火大亨（Arms Dealer） | 黄 + 弹药剪影 |
| 鹰眼（Hawkeye） | 青（cyan）+ 准星剪影 |
| 完美打击成功 | 白闪，并有和失败分开的反馈 |
| 完美打击失败 | 失败不用近白闪（现有成败反馈保留） |

三派身份图标在下方「本项目原创」。效果数值仍 Design-TBD。AC-08 的九条增益图标不在这里。

## 署名

Quaternius 与 Kenney 的素材是 CC0。署名不强制，欢迎保留。Quaternius 的通用许可证 QAL v1.0（2026-08-28）禁止把素材单独再分发，所以仓库里只放游戏实际用到的文件，不放整包。

## 已入库

| 仓库内文件 | 来源文件 | 素材包 | 页面 | 许可证 | 下载日期 | SHA-256（前 16 位） |
| --- | --- | --- | --- | --- | --- | --- |
| `assets/models/weapons/ak.gltf` | `Guns/glTF/AK.gltf` | Quaternius — Toon Shooter Game Kit | https://quaternius.com/packs/toonshootergamekit.html | CC0（页面标注） | 2026-10-23 | `7320d771b829e2dc` |
| `assets/models/characters/enemy.gltf` | `Characters/glTF/Character_Enemy.gltf` | Quaternius — Toon Shooter Game Kit | https://quaternius.com/packs/toonshootergamekit.html | CC0（页面标注） | 2026-10-23 | `60c77a900ddd7608` |
| `assets/models/characters/hazmat.gltf` | `Characters/glTF/Character_Hazmat.gltf` | Quaternius — Toon Shooter Game Kit | https://quaternius.com/packs/toonshootergamekit.html | CC0（页面标注） | 2026-10-23 | `43d8c6d6e7e95647` |
| `assets/models/characters/soldier.gltf` | `Characters/glTF/Character_Soldier.gltf` | Quaternius — Toon Shooter Game Kit | https://quaternius.com/packs/toonshootergamekit.html | CC0（页面标注） | 2026-10-23 | `d1395255f7cfa8f7` |
| `assets/audio/hit_body.ogg` | `Audio/impactPunch_medium_001.ogg` | Kenney — Impact Sounds | https://kenney.nl/assets/impact-sounds | CC0 | 2026-10-23 | `e71d23abcc3f10d9` |
| `assets/audio/hit_head.ogg` | `Audio/impactPlate_light_002.ogg` | Kenney — Impact Sounds | https://kenney.nl/assets/impact-sounds | CC0 | 2026-10-23 | `8ac5869ea434cf0d` |
| `assets/vfx/muzzle.png` | `PNG (Transparent)/muzzle_02.png` | Kenney — Particle Pack | https://kenney.nl/assets/particle-pack | CC0 | 2026-10-23 | `96164063353cc038` |
| `assets/vfx/spark.png` | `PNG (Transparent)/spark_05.png` | Kenney — Particle Pack | https://kenney.nl/assets/particle-pack | CC0 | 2026-10-23 | `9624ea2017b8b276` |
| `assets/vfx/puff.png` | `PNG (Transparent)/smoke_04.png` | Kenney — Particle Pack | https://kenney.nl/assets/particle-pack | CC0 | 2026-10-23 | `2db2f69874cdb1e5` |
| `assets/models/weapons/knife.glb` | `Characters/glTF/Character_Enemy.gltf` 里的 `Knife_1` 网格 | Quaternius — Toon Shooter Game Kit | https://quaternius.com/packs/toonshootergamekit.html | CC0（页面标注） | 2026-10-26 | `7d24319650c01c86` |
| `assets/models/weapons/axe.glb` | `tools/melee_sources/斧子.fbx`（`Weapon_DoubleAxe`，用户提供） | 待确认（Quaternius — Pirates 包） | 无 | **待确认**，见下 | 2026-10-26 | `2812579b6314ccda` |
| `assets/models/weapons/tachi.glb` | `tools/melee_sources/太刀.fbx`（`Weapon_Cutlass`，用户提供） | 待确认（Quaternius — Pirates 包） | 无 | **待确认**，见下 | 2026-10-26 | `81284656ec36b6d8` |
| `assets/models/weapons/shotgun.glb` | `tools/gun_sources/Shotgun.fbx`（用户提供） | Quaternius — Toon Shooter 套件 | 待确认 | **待确认**，见下 | 2026-10-26 | `a2c3383f896ba8a1` |
| `assets/models/weapons/sniper.glb` | `tools/gun_sources/Sniper_2.fbx`（用户提供） | Quaternius — Toon Shooter 套件 | 待确认 | **待确认**，见下 | 2026-10-26 | `2669f9bd65995543` |

## 角色模型

三个角色来自同一个包，骨骼（43 根）和 17 个动画完全一样，原样拷入，没有导出或改动。

- `enemy.gltf`：小怪（`actors/enemy/enemy.tscn`）。
- `hazmat.gltf`：Boss。`boss.tscn` 设 `Enemy.model_scene`，运行时换掉默认模型，挂在骨骼上的头、躯干命中框原样搬到新骨骼上。
- `soldier.gltf`：原玩家的影子身体，2026-11-03 起不再使用（玩家改成下面的灰白晶体人形）；文件保留在仓库。

截图见 `docs/proof/characters/`。

## 两把枪模型的导出

`shotgun.glb` 和 `sniper.glb` 是从用户给的 FBX **导出**的，不是原始文件（原始 FBX 在 `tools/gun_sources/`，带 `.gdignore`，Godot 不扫描）：

- 握点（扳机手的位置）挪到原点，枪口朝 Godot -Z，上方 +Y；长度按第一人称重定：霰弹枪 155 cm → 88 cm，狙击枪 175 cm → 108 cm。
- 握点取长度的 26%（从枪托那端量），所以枪托留在原点后面 23 / 28 cm，摆到镜头前时正好被近裁剪面切掉。
- 两处是**声明**而不是自动判断：`muzzle: max`（这套模型枪口朝 +X；泵动霰弹枪的枪托比前端细，窄头猜测会反）和狙击枪的 `flip_up: True`（PCA 主轴符号不确定，第一版镜筒朝下）。脚本仍会算窄头猜测、把两端半径打进日志，方向一律再用 `docs/proof/guns/` 里的侧视/腰射截图复核。
- 历史导出源码已归档到 `tools/archive/legacy_weapons/export_gun_models.py`；只用于来源追溯，重现旧导出使用归档 README 指定的旧提交。

## 三把近战模型的导出

`knife.glb`、`axe.glb`、`tachi.glb` 都是从上面登记过的源文件里**导出**的，不是原始文件：

- 握点挪到原点，刃朝 -Z（Godot 的前方），刀面法线朝 +X。三个模型同一个约定，换一把不用改代码。
- 握点判定看的是「哪一端更窄」，但弯刀的护手比手柄宽（19 cm 对 5 cm），这条规则会把手握点判到刀尖。所以 历史 `tools/archive/legacy_weapons/export_melee_models.py` 里那把刀显式写 `grip_at="wide"`，导完再用截图核对握点在哪一头。
- 长度统一到手感的实际尺寸：匕首 0.46 m、斧 0.92 m、太刀 1.00 m。原始文件分别大 3.1 倍、1.1 倍、1.2 倍。
- **握点之后的部分会被切掉**（`trim_behind_grip`，目前只给斧开）：第一人称模型没有手，握点后面那截柄会吊在眼睛前面，斧的圆形柄头在挥砍全程就是一坨灰球。斧的握点定在离柄尾 20%（落在棕色木柄上），切面盖平，所以画面里看到的是柄的截面。
- 两个 FBX 自带一张内嵌贴图 `Atlas_Pirate.png`；GLB 里贴图是嵌进去的，Godot 导入时抽成 `axe_Atlas_Pirate.png` / `tachi_Atlas_Pirate.png` 放在模型旁边。这两个 PNG 是导入产物，不是新素材。
- 历史导出源码已归档到 `tools/archive/legacy_weapons/export_melee_models.py`，不再作为当前入口。旧版改 `target_length` 或 `grip_inset` 之后要同步改 `.tres` 里的 `blade_length`（= `(1 - grip_inset) * target_length`）：匕首 0.405、斧 0.736、太刀 0.88。

**源文件位置：** 原始 FBX 放在 `tools/melee_sources/`（带 `.gdignore`，Godot 不扫描），因为这台机器的沙箱不允许写仓库外的 `../third_party_sources/`；压缩包 `Axe by Quaternius - FkzZ6I1zjT.zip`、`Cutlass by Quaternius - tzwQ8g5dBy.zip` 仍在仓库外的父目录里。有 `../third_party_sources/` 的机器可以把两个 FBX 原样搬过去，只改导出脚本里 `SOURCES` 一行。`斧子.fbx` 的 SHA-256 是 `74d2aa994826be0a`，`太刀.fbx` 是 `3bb8e530e6317132`（前 16 位）。

**待办：** 这两个 FBX 是用户直接放进仓库的，素材包和许可证明都没有登记。按本文政策，清单外素材需要 Art + PM 批准；在补上之前，这两个 GLB 不能算正式入库。

## 代码生成的素材

| 内容 | 位置 | 许可证 |
| --- | --- | --- |
| 枪声、换弹声、空仓声 | `weapons/procedural_audio.gd`，运行时生成 | MIT，移植自 Ironline 1944，许可证全文见 [`docs/licenses/ironline-1944-MIT.txt`](licenses/ironline-1944-MIT.txt) |
| 准星 | `ui/crosshair.gd`，运行时绘制 | 本项目 |

## HUD 武器剪影图标

`assets/ui/weapons/{ak,shotgun,sniper,knife,axe,tachi}.png` 由本仓库已有武器模型用 `tools/render_icons.tscn` 渲染：256×128、透明背景、不发光白色剪影、统一侧视（枪口 / 刀尖朝右）。它们不是新增第三方素材，许可证随上表对应模型。重新生成：

```bash
godot --path . res://tools/render_icons.tscn
```

护盾技能图标 `assets/ui/abilities/shield.svg` 为本项目绘制。

## 本项目原创

AC-06 的流派身份图标。Low-poly / Toon 平涂，颜色和剪影锁在 [STYLE.md](STYLE.md)。本项目绘制，不是第三方包，也不从 `../origin/` 拷贝。随本仓库使用。

| 仓库内文件 | 内容 | 许可证 |
| --- | --- | --- |
| `assets/ui/schools/berserker.svg` | 狂战士：`#E0242A` 底 + `#6E1218` 斧头剪影 | 本项目 |
| `assets/ui/schools/arms_dealer.svg` | 军火大亨：`#F5C400` 底 + `#8A6800` 弹药剪影 | 本项目 |
| `assets/ui/schools/hawkeye.svg` | 鹰眼：`#14C8D4` 底 + `#0A6670` 准星剪影 | 本项目 |

游戏里由 `SchoolBadge`（`TextureRect`）画在增益选择界面的「流派方向」一排。竖切要显示某一派时调用 `SchoolBadge.setup(school)`。对照图：`docs/proof/issue-13/`。

## 2026-10-27：九增益图标与当前身份

本次沿用用户已完成的九增益改进，当前 `SchoolCatalog` 为枪械、刀具、技能三派：枪械沿用黄色弹药身份图，刀具沿用红色斧头身份图，技能身份共用下表的紫色 `skill_unlock.svg`。上面的狂战士、军火大亨、鹰眼和旧对照图保留为历史方案；`hawkeye.svg` 仍保留，但不代表本次技能派。卡片与玩法默认值见 [Buff 当前实现](Buff当前实现.md)，接入范围见 [ADR 0006](adr/0006-nine-buffs-and-entry-choices.md)。

以下九张均从用户维护的九增益源码版迁入，为 128×128 的项目内 SVG 绘制，不是从第三方素材包或旧 `origin` 提取的图片。技能三图沿用用户已确定的紫色；`skill_unlock.svg` 按用户的黑豹面具视觉参考绘制，源文件注明 Marvel Black Panther fan icon，没有下载或嵌入官方图片，不将其登记为第三方 CC0 素材。以下 SHA-256 是本次迁入文件的完整实际哈希，日期为接入登记日，并非外部下载日期。

| 仓库内文件 | 内容与来源 | SHA-256 |
| --- | --- | --- |
| `assets/ui/buffs/firearm_damage.svg` | 危险弹匣；沿用用户版本的弹匣与爆炸 SVG | `f67648fd137b9f85b0d8465045585eaf6425b4b2c2ad6e96b7702606e3d7f9cc` |
| `assets/ui/buffs/firearm_rate.svg` | 快速扳机；沿用用户版本的子弹与速度线 SVG | `e6b0ccc35a092988fac5fcc69d52f2ded659f0d22cf4d910d6faeae9d538bdfa` |
| `assets/ui/buffs/firearm_magazine.svg` | 扩容弹匣；沿用用户版本的加号弹匣 SVG | `7798676dbff642323ef28b6fdf17e396298153b285be717befc4ae4ec2306c85` |
| `assets/ui/buffs/blade_damage.svg` | 子弹收藏家；沿用用户版本的刀刃与收藏弹头 SVG | `3a2c11173150b983e2393d4e9780ebaa2b535565a27eaee1c42f0ebdbbfb2271` |
| `assets/ui/buffs/blade_speed.svg` | 疾风连斩；沿用用户版本的多道刀光 SVG | `175666cc34ebe1022b3896cb1ed6712f645b20e68608ec546ae0321cdbdf2c6f` |
| `assets/ui/buffs/blade_range.svg` | 长刃改造；沿用用户版本的加长刀刃 SVG | `913ddac83fa22a2e617d4e0d4883939e5199b2f090fd7eea0bb6e840cef44672` |
| `assets/ui/buffs/skill_unlock.svg` | 反击护盾与技能身份；沿用用户版本的紫色自绘黑豹面具 SVG，视觉参考如上 | `2990b600034a0cab787c96ef3e849a4f1219799aa699ae7a5d035a50c6e7557b` |
| `assets/ui/buffs/skill_duration.svg` | 持久屏障；沿用用户版本的紫色计时护盾 SVG | `0c523de1decbace848d8d70344e93342d0196d1ab6a754e2a8ac19f0af75c7e7` |
| `assets/ui/buffs/skill_cooldown.svg` | 能量回流；沿用用户版本的紫色环形回流 SVG | `fd2adce06a32b4f5e016f86c199262e0be759dd64f23a8948b4034058aac027f` |

每张 SVG 的 `.import` 设置随文件提交；不提交 `.godot` 导入缓存。爆炸弹匣、收藏弹、护盾遮罩与反击波由现有组件绘制，不新增外部贴图或模型。本次保留团队两小关加 Boss 的地图与素材，没有迁入城市素材版或未来候选内容。

## 2026-11-01：Pride 开场图集

按用户要求将已完成的 Sloth 开场任务 #45 开场放在本游戏启动前。`docs/levels/sloth-opening/assets/pride-atlas.png`（#147 从旧运行目录原样归档）为本次项目内 imagegen 生成与编辑的六格透明图集（1024×1536），不是从 `origin` 或剧集提取的素材，不标为 CC0。仅借鉴用户给出的复古卡通表演参考，没有提交剧集截图或原角色素材。来源、提示词和手绘皇冠设计见 [生成记录](levels/sloth-opening/assets/PROMPT.md)。

SHA-256：`9eefbb752fb862976a6e2433841ffbea6c66ba5aebf86906fe7722f74b8a5840`。保留工程内导入设置；灰白几何、渐变材质和提示音由脚本生成，字体调用系统已有字体，未打包外部字体文件。开场资源全部在本仓库内，运行不依赖 Mind-Freak 文件夹。

概念评审图 `docs/levels/sloth-opening/assets/pride-concept.jpg` 同为本次生成，仅 JPEG 重编码；SHA-256：`87a6b70ae81c35fd982244d66800d3d440731bd206db548363576f4312e0a67b`，不被运行时代码引用。

## 2026-11-03：红晶体敌人（自有素材）

`assets/models/characters/red_crystal_enemy_*.glb` 由本项目的美术导出管线产出（源工程和导出器
在仓库外，不随仓库分发）。三份文件共用同一批网格：5,155 顶点 / 2,211 三角 / 24 骨，规格与用法见
[RED_CRYSTAL_ENEMY.md](RED_CRYSTAL_ENEMY.md)。

| 仓库内文件 | 内容 | 素材包 | 页面 | 许可证 | 导出入库日期 | SHA-256（前 16 位） |
| --- | --- | --- | --- | --- | --- | --- |
| `assets/models/characters/red_crystal_enemy_static.glb` | 11 件网格合并成 1 个，绑定姿势已烘焙 | 无（内部导出） | 无 | 项目自有 | 2026-11-03 | `3f8afcf5dd5bb816` |
| `assets/models/characters/red_crystal_enemy_rigged.glb` | 11 件蒙皮网格 + 24 根关节 | 无（内部导出） | 无 | 项目自有 | 2026-11-03 | `bfb49c86c7d7f1bd` |
| `assets/models/characters/red_crystal_enemy_parts.glb` | 11 件刚性部件，按各自主骨取枢轴 | 无（内部导出） | 无 | 项目自有 | 2026-11-03 | `2fa065d1bbe35893` |

**许可：项目自有（内部素材）。** 源工程与来源凭证不随仓库分发，由 Art 负责人归档；要做对外
物料（宣传素材、发行包）前先找 Art 负责人取凭证。三个文件现在只当**候选外观**放在
`assets/models/characters/`，**没有接进** `actors/enemy/`，也不算进 MVP 优先清单。

配套材质与着色器是本项目写的，不涉及第三方来源：`assets/materials/red_crystal_material.tres`
（`StandardMaterial3D` 近似）、`assets/materials/red_crystal_crystal.gdshader` +
`red_crystal_material_shader.tres`（菲涅尔边缘 + 自发光）。三份文件里的颜色数值
（`_Color`、`_EmissionColor`、`_SpecColor`）取自源材质。

出图与实机验证记录见 [docs/proof/crystal-enemy](proof/crystal-enemy/README.md)。

## 2026-11-03：红晶体敌人的动画与碎裂碎片（自有素材）

`assets/models/characters/red_crystal_enemy_animated.glb` 是上一节 `rigged` 的同批网格加 23 个人物
剪辑；`assets/models/characters/red_crystal_enemy_shards.glb` 是同一批面按 11 个部位切成的 56 片
碎屑。两份都由本项目的美术导出管线产出（源工程和导出器在仓库外，不随仓库分发），规格、剪辑表和
用法见 [RED_CRYSTAL_ENEMY.md](RED_CRYSTAL_ENEMY.md)。

| 仓库内文件 | 内容 | 素材包 | 页面 | 许可证 | 导出入库日期 | SHA-256（前 16 位） |
| --- | --- | --- | --- | --- | --- | --- |
| `assets/models/characters/red_crystal_enemy_animated.glb` | 11 件蒙皮网格 + 24 骨 + 23 个剪辑（30 fps） | 无（内部导出） | 无 | 项目自有 | 2026-11-03 | `c2a219a3e021b38d` |
| `assets/models/characters/red_crystal_enemy_shards.glb` | 56 片碎屑，按 `SHARD_m_<部位>_<序号>` 分组 | 无（内部导出） | 无 | 项目自有 | 2026-11-03 | `aa0d516abde333ab` |
| `assets/materials/red_crystal_crystal_shard.gdshader` | 碎屑着色器：同一套观感，菲涅尔边缘光与高光压低 | 无（本项目编写） | 无 | 项目自有 | 2026-11-03 | `0cb1c522525329d6` |
| `assets/materials/red_crystal_material_shard.tres` | 上面着色器的现成 `ShaderMaterial` | 无（本项目编写） | 无 | 项目自有 | 2026-11-03 | `dd8fb309ac6953f6` |

**许可：项目自有（内部素材）。** 源工程与来源凭证不随仓库分发，由 Art 负责人归档；要做对外物料
（宣传素材、发行包）前先找 Art 负责人取凭证。两份 GLB 仍然只当**候选外观**，**没有接进**
`actors/enemy/`：要当敌人外观用，另开一个 PR 改 `enemy.tscn` 的 `model_scene`。

校验口径与上一节一致：`python tools/crystal_enemy/check_glb.py assets/models/characters/red_crystal_enemy_animated.glb`
（会打印蒙皮后包围盒 1.687 × 1.948 × 0.394）、
`python tools/crystal_enemy/check_normals.py assets/models/characters/red_crystal_enemy_*.glb`
（缠绕与顶点法线一致率 1.000，五个 GLB 都是）；Godot 侧 `--check` 与实机图见
[docs/proof/crystal-enemy](proof/crystal-enemy/README.md)。

## 2026-11-03：玩家晶体身体（自有材质）

玩家的影子身体从 `soldier.gltf` 换成了 `red_crystal_enemy_animated.glb` 的灰白版本：
`actors/player/protagonist_body.tscn` 实例化上面已登记的 GLB（统一缩放 0.9，身高 1.75 m），
`actors/player/shadow_body.gd` 在 `SHADOWS_ONLY` 下只投影子，站着播 `idle`、移动播 `run`。
模型本身不重复登记，这里只新增材质。

| 仓库内文件 | 内容 | 素材包 | 页面 | 许可证 | 导出入库日期 | SHA-256（前 16 位） |
| --- | --- | --- | --- | --- | --- | --- |
| `assets/materials/protagonist_crystal_material.tres` | 玩家影子身体材质：复用 `red_crystal_crystal.gdshader`，灰白基色、弱自发光、冷色边缘光 | 无（本项目编写） | 无 | 项目自有 | 2026-11-03 | `dfa5b91de24cd05e` |

该着色器写 `ALPHA`，混合材质不参与阴影贴图，所以 `shadow_body.gd` 用一层不透明的灰白
`StandardMaterial3D` 当 `material_override` 负责投影，晶体材质放在 `material_overlay`
负责外观。影子身体还会按玩家手里的枪在右手上举着同一把武器模型（`ak.gltf`、`shotgun.glb`、
`sniper.glb`，均为上面已登记的既有素材，没有新增资产）。截图与复现命令见
[docs/proof/protagonist-body](proof/protagonist-body/README.md)。
这次只把 GLB 用于玩家的影子，敌人外观仍未接入 `actors/enemy/`。


## 2026-11-04 · Sloth敌人独立备用包

[备用目录](../prototypes/sloth_enemy_reserve/README.md)由.gdignore隔离，未接入正式游戏。`sloth_visual.gd`构建原创披风/链环/茧壳，`sloth_cloth.gdshader`为原创布料材质；`01-lineup.jpg`、`02-mantle-rear.jpg`为本项目Godot原生截图。来源与SHA-256见[包内登记](../prototypes/sloth_enemy_reserve/ASSETS.md)。复用既有红晶体GLB，不重复或新增第三方资源。


### Sloth备用修订：藏青与按命中点碎裂

仅在独立备用实例中改藏青，沿用已登记的56片red_crystal_enemy_shards.glb；新增sloth_shatter.gd负责当前姿态、命中点起裂、暂停和回收。新版01-lineup.jpg、02-mantle-rear.jpg、03-impact-shatter.jpg、04-cloak-throw.jpg均为原生渲染截图；文件来源与SHA-256见[备用包登记](../prototypes/sloth_enemy_reserve/ASSETS.md)。正式模型、材质和玩法不变。

### Sloth备用披风强化

新增05-cloak-evade.jpg、06-charge-lock.jpg、07-fast-release.jpg为Godot原生截图，分别展示闪避反馈、凝聚锁向和快速释放；05使用强制触发演示。只作JPEG重编码，没有新增第三方素材。最新SHA-256见[备用包登记](../prototypes/sloth_enemy_reserve/ASSETS.md)。

2026-11-05新增备用`08-windows-opengl.jpg`为Windows OpenGL实际渲染截图，仅JPEG重编码；SHA-256见[备用包登记](../prototypes/sloth_enemy_reserve/ASSETS.md)。没有新增第三方资源。


## 2026-11-08 · Sloth场景独立备案包

[场景备用预演](../prototypes/sloth_scene_reserve/README.md)基于main5292b92（已合并弹匣#88与敌人备用#92），由外层.gdignore隔离，内层viewer为独立Godot工程。新增前两关复层庭院与Boss云海圣殿的程序几何、原创地面/天空/云层材质和原生截图；来源、SHA-256及当前验证见[包内登记](../prototypes/sloth_scene_reserve/ASSETS.md)。没有新第三方素材、生成式图片或正式游戏素材替换。

## 2026-11-08 · Sloth 可玩整合草稿

本次按用户明确要求将上述两套备用中的原创内容提取为游戏运行文件，历史备用包不改。当前 `actors/enemy/sloth/sloth_visual.gd`、`sloth_shatter.gd` 和 `assets/materials/sloth_cloth.gdshader` 源自已合并敌人备用 #92；`environments/sloth/{architecture,courtyard}.gd` 及 `floor/stone/sanctum_sky/cloud_sea.gdshader` 源自已合并场景备用 #96，移除预演控制、接入真实碰撞/导航并修订。均为本项目原创程序几何与材质，由 Codex 协助修改，无新增第三方资产或生成式图片。

运行时继续复用此前登记的红晶体动画/56 片碎屑 GLB，只覆盖实例藏青材质，不改原红色资源；旧 Boss 的 Hazmat 来源仍按上方历史登记。此前“敌人未接入”的段落记录当时事实，本次草稿已接入三种 Sloth 小怪，并未替换成完整巨像 Boss。

[整合证明](proof/sloth-integration/README.md) 内 JPEG 是本轮 Godot 4.7.2 Windows Forward+ 原生 PNG 的缩放/JPEG 重编码，无重绘；四连发图使用观察相机，流程图保留真实游戏 HUD。来源文件与图像 SHA-256 见 [SHA256SUMS](proof/sloth-integration/SHA256SUMS.txt)，文本哈希使用仓库 LF 字节。

### 同日紧凑战场修订

`environments/sloth/{architecture,courtyard}.gd` 继续使用上述本项目原创程序几何，重排实际地板/碰撞/掩体与外围建筑，未新增第三方模型或材质。[紧凑战场证明](proof/sloth-compact/README.md) 的 JPEG 为本轮 Windows Forward+ 原生截图，仅缩放和JPEG重编码；当前几何源码/生成地图与新截图哈希见 [紧凑版SHA256SUMS](proof/sloth-compact/SHA256SUMS.txt)。前一节的宽场截图、源码哈希、性能和实战轨迹保留提交 `1a7b86c` 当时的历史含义，不表示当前文件字节或性能。

### 同日持续反击盾与主动敌群

沿用项目原创紫盾/反击波与服饰材质，无新增第三方模型、贴图、字体或音频。G槽蓄能弧和容量条为Godot程序绘制；新增少量掩体仍为现有几何材质。[当前4张JPEG](proof/counter-pressure/README.md)是本轮Windows Forward+原生PNG的缩放/JPEG重编码，无生成式重绘；前三张为真实选卡/G/敌弹定点验证，第四张为开场敌群观察。当前代码/地图与图片来源哈希见[SHA256SUMS](proof/counter-pressure/SHA256SUMS.txt)。紧凑版旧目录记录`47bb39f`时的低密度/旧盾结果，源码哈希与数值保留历史意义。

### 同日波次微调取证

[波次微调的2张JPEG](proof/wave-tuning/README.md)为本轮Godot4.7.2 Windows Forward+原生PNG缩放/JPEG重编码，分别为开场5名守卫和据点开放后4名增援小地图；无新美术资产或生成式重绘。来源与当前生成器/地图/增援代码哈希见[SHA256SUMS](proof/wave-tuning/SHA256SUMS.txt)。前轮`counter-pressure`目录的源码哈希和7/11/11波次对应`8a6fa90`历史提交，不能替代当前5/9/9、4人增援结果。

## Epic 1 原创几何与图标

手枪与意志短刃在 Blender 中制作，由本项目原创脚本生成网格并导出 GLB；保留 `.blend` 和 `tools/epic1_models/generate.py`。建模风格参考 SUPERHOT，未使用其模型或贴图。完整第一人称身躯直接复用上文已登记的原角色网格与骨骼、主角材质及预切碎片，不新增第三方素材，也不从旧工程拷素材。两张 SVG 为本项目原创几何剪影，与项目代码使用同一许可；Godot 在运行时生成晶体声音，无外部音频。

| 文件 | 来源 | SHA-256 |
| --- | --- | --- |
| `weapons/obsidian_pistol/pistol_icon.svg` | 本项目原创 | `e1f55a3c0332ce86b5bffd610152fd05bf4676d4425ad6ac07b3311b2058720e` |
| `weapons/mind_blade/mind_blade.svg` | 本项目原创 | `5d4a027b1a5afcae43408ff33eb6afd18222d76839e777fe3700b010b2dac684` |
| `assets/models/weapons/obsidian_pistol.glb` | 本项目原创，含 `Boon_Strip` 灯带。由 `tools/epic1_models/obsidian_pistol.blend` 导出，采用项目许可 | `6b9786b3bfa30837b8b021f31d41e49a4b832db308db0303a35868a1195a9cb8` |
| `assets/models/weapons/mind_blade.glb` | 本项目原创；`tools/epic1_models/mind_blade.blend` 导出，项目许可 | `dbeb12ce0ae2780b0d5c26be1afc51bb8046a89b5cd8582b7c673c24ec3d295f` |
| `assets/models/characters/protagonist_hands.glb` | 本项目原创。由 `tools/protagonist_hands/author.py` 生成五套双手握姿和短刃左手握姿，沿用主角骨架与项目许可。[原生对照](proof/hand-fit/README.md) | `f8d3b197768d56547dc5f34428a74f896c04a888d74a0180f0b79587539a3604` |

模型源面数、三角化数量、尺寸、轴转换与各部件原点见 [导出记录](../tools/epic1_models/manifest.json)。原始 Blender 文件枪口/刀尖朝 -Y、Z 向上，导出副本旋转并烘焙后符合 Godot -Z 向前、+Y 向上；运行时不用旋转补偿。

本次将 2026-11-03 的影子身体升级为完整第一人称身躯，仅头部保持 `SHADOWS_ONLY`，移除旧枪影副本。裂痕只沿原网格的非共面晶体接缝，统一黑色；渲染副本保留原三角形、蒙皮和顶点位置，0 级恢复原资源。原 GLB、材质与预切碎片不修改。原生截图与测试见 [Epic 1 验收记录](proof/epic1/README.md)。

### 武器多视角设计参考

以下两张为用户提供的本项目设计稿，作为 Blender 轮廓参考；精确尺寸以 `NARRATIVE_FOUNDATION.md` 第 8 节文字为准。原图保持原样，图内存在少量互相冲突的尺寸和护圈细节，不作为独立工程尺寸约束。

| 文件 | 来源 | SHA-256 |
| --- | --- | --- |
| `docs/assets/obsidian_pistol_turnaround.jpg` | 本项目设计参考，用户提供 | `7d74ab5007ece8274fa3889664ab69ff1bfdc2ff311663e2ee99aa7db2cbe7a9` |
| `docs/assets/mind_blade_turnaround.jpg` | 本项目设计参考，用户提供 | `e3beade77687cbcb505a6342f1b6dd057001a5cd3ec902d0c92ff06d84fa698f` |

## #105：原角色升级为第一人称完整身躯

复用上文登记的 `red_crystal_enemy_animated.glb`（11 个部位、24 骨）、`red_crystal_enemy_shards.glb`（56 个预切碎片）与 `protagonist_crystal_material.tres`；没有新角色素材，原文件保持不变。此前只投影的身体现在仅头部保持 `SHADOWS_ONLY`，胸腹、双臂和双腿可见，旧独立枪影副本移除。

裂缝沿原网格非共面晶体接缝，统一黑色。渲染副本保留原三角形、顶点位置、法线、UV、骨索引与权重，仅增加边距离/选择属性；0 级恢复原资源。材质与碎片姿态逐实例管理。原生取证为 Godot 4.7.2 Forward+ 直接截图，见 [#105 验收记录](proof/issue-105/README.md)。

## Epic 2：门扉与赐福身份图标

以下八张 SVG 为本项目原创代码绘制，不下载第三方图片，不从旧工程提取；许可证随本项目。对应四系徽记、双重共鸣及三种房间奖励展示。PNG 证明是 Godot 4.7.2 Forward+ 直接截图，未重绘；界面测试图使用可控 BoonData，实际关卡记录单独注明。

| 文件 | SHA-256 |
| --- | --- |
| `assets/ui/boons/dual.svg` | `7b10bbc1218ba3792afa124013910055df0567f47096e7216aa161baf1c44e32` |
| `assets/ui/boons/fear.svg` | `a1f2415e9ebd92d2d4813f181c10a6e274691cbaaf80cf8125bf1ab03fed2039` |
| `assets/ui/boons/resonance.svg` | `162e3f6b9d3440989edf94ba9ab045e2dc2a3544c342b20a8179eb8926f19856` |
| `assets/ui/boons/shop.svg` | `2a92ca59d1f9896757e21190d8bf95392d1251f82c95dc3fc48bca50854b45bd` |
| `assets/ui/boons/sloth.svg` | `73e9ad4b2ebafe3c0c00b0e7f7f6cbe6ac0d466ee6e304d959059c9516b58b9d` |
| `assets/ui/boons/sorrow.svg` | `bc81cb3150f9e589f4651e13f25fc397fabe5d32371df1c45c0154aa2b2db0b7` |
| `assets/ui/boons/vitality.svg` | `de7d2e9f494f6154f68250862a331bf225bfdfbdef328565d0adb9be282f1da4` |
| `assets/ui/boons/wrath.svg` | `e2f552e6b6494e965a4352ceaac0a937bc600d76fb3a83bc94f410f4b54b3221` |

## #147 原创皇冠与中文开场语音（2026-11-10）

Pride 的 A3 皇冠是项目原创的中空六尖金晶模型，由 Blender 生成 144 个平面着色三角面。金晶材质复用主角的水晶光学着色器。
生成脚本、可编辑 Blender 源文件、尺寸与导出哈希见 [皇冠建模目录](../tools/crown/model/)。

| 资源 | SHA-256 |
| --- | --- |
| `assets/models/crown/pride_crown.glb` | `392abac47aaa385e86e5c58b0dda4660fc5d6dff10089413669e74dd00e43283` |
| `assets/materials/crown_crystal_material.tres` | `723872b808584029ff5fb1f571468fbf82aa4fb489876dcadb9d5bdf151a523a` |

六段原创项目台词使用官方 [Kokoro-82M-v1.1-zh](https://huggingface.co/hexgrad/Kokoro-82M-v1.1-zh) 固定版本 `01e7505bd6a7a2ac4975463114c3a7650a9f7218` 离线生成；模型与推理代码均为 Apache-2.0。官方模型卡声明中文专业数据由 LongMaoData 获许可提供。皇冠使用标准女声 `zf_001`，面试声使用标准男声 `zm_010`，不克隆他人身份。只分发24kHz单声道PCM16输出，不分发模型/引擎，不标为CC0。原Windows SAPI输出已替换，旧脚本显式阻止再次生成。

复现脚本、固定模型/音色哈希、原文与逐句参数见 [语音生成说明](../tools/cinematic/voice_assets.md) 和 [完整manifest](../tools/cinematic/voice_assets_manifest.json)；工具Apache许可原文已保留。当前工具没有音频听感输入；波形/真实解码播放不等于人工发音与情绪验收。心跳和耳鸣仍为本项目原创数学波形。

| 文件 | 秒 | SHA-256 |
| --- | ---: | --- |
| `assets/audio/crown/opening/better.wav` | 5.825 | `a1b72f9e5f690364adedfd72270bdb03e7096fa5c0e62054836aab7a58e7b613` |
| `assets/audio/crown/opening/care.wav` | 7.050 | `e3989058caa04536db048eb7b8ddf211663e2e8d61952f60087f1387e2b7576e` |
| `assets/audio/crown/opening/interview.wav` | 7.600 | `37b0bf581011072289b12ad35869bbd1d8561f21149a76b8582e134284ea4f9a` |
| `assets/audio/crown/opening/invitation.wav` | 7.625 | `21d9fee7f7a93687a3a704c2296295f8466981bcd0f1c3e6c27058db193ace9e` |
| `assets/audio/crown/opening/obstacle.wav` | 6.725 | `cdc62d01f8785409a921c714b940db3429419ee003d2e8e3adf0efbdef9963d1` |
| `assets/audio/crown/opening/wake.wav` | 4.850 | `fbe10da257756b7316ee21fe09622eebc9921e44f554d9b18ed00455864c84d0` |

## #148 随行皇冠动态语音（2026-11-10）

11段原创项目台词使用#147登记的官方 Apache-2.0 Kokoro-82M-v1.1-zh，同一标准女声 `zf_001`，本机离线生成24kHz单声道PCM16；按句使用0.92/1.00/1.08语速表达叙事节奏，精确参数/哈希见 [manifest](../tools/cinematic/voice_assets_manifest.json)。仅分发输出，不分发模型/引擎，不标为CC0。旧SAPI生成脚本已显式阻止执行。3D冠及发光Shader仍为本项目原创。波形、时长、实际解码播放已验证，未完成人工听感验收。

| 文件 | 秒 | SHA-256 |
| --- | ---: | --- |
| `assets/audio/crown/dynamic/deep.wav` | 6.550 | `ec543a6c12c52fe1d1165b8e3a74a5e3d4c92e964a4617287e7a5d3c34eaefc0` |
| `assets/audio/crown/dynamic/deep_abyss.wav` | 6.875 | `23205e802fdd388eac97e7b24629a17fea3bb1beafe977e81d37c7534fd208c3` |
| `assets/audio/crown/dynamic/early.wav` | 6.850 | `3ccf151100439726c992094ee27c8de72e87442ffaba7a3cf71f14288bd38dac` |
| `assets/audio/crown/dynamic/early_abyss.wav` | 6.750 | `231f5ac88c951add9ec231a9b3ddeecc9b102eafbdaba6d593820ebad1b4a211` |
| `assets/audio/crown/dynamic/first.wav` | 6.950 | `a2f5a2d57260723adadb4e61d5228aebba9d185be97df352f1f43678c6c6fed6` |
| `assets/audio/crown/dynamic/floor2.wav` | 5.375 | `75c94d291eda59dd50656021a05ce149177379a4fb04e5574c3fb90b368e784c` |
| `assets/audio/crown/dynamic/floor3.wav` | 5.425 | `e978951ea4d2afe5b23e03a749f62017d8118c1322097dc5c404dabf352c2f59` |
| `assets/audio/crown/dynamic/floor4.wav` | 4.925 | `80296081db08becde9a986bffdb3ff74afc59f4cffc898428676cc7320eb1b2f` |
| `assets/audio/crown/dynamic/floor5.wav` | 5.300 | `60ff0c0aaad859c4c9b476709c292e00db1ccf2a8807e58ce7ccf0e6a9a67d47` |
| `assets/audio/crown/dynamic/veteran.wav` | 3.425 | `20eee70b053d282f6afa92c897ecf16b02b352cb90b194e0cf3e904e15ba8d61` |
| `assets/audio/crown/dynamic/veteran_abyss.wav` | 3.800 | `f865e7d60479368200bdfe28fb32c2a4fd9669f39fe3b0fc0907b352252d99b9` |

## #149 金缮重组素材（2026-11-10）

BodyReassembly复用既有原始白晶身体与56片几何，GLB不变；Shader与编排为原创。五句自我接纳台词由#147登记的官方 Apache-2.0 Kokoro-82M-v1.1-zh 标准男声 `zm_010` 离线合成24kHz单声道PCM16。只分发输出，不分发模型/引擎，不标为CC0。许可、固定revision、声线与逐句语速见 [生成说明](../tools/cinematic/voice_assets.md) / [manifest](../tools/cinematic/voice_assets_manifest.json)；旧SAPI生成入口显式阻止执行。

| 文件 | 秒 | SHA-256 |
| --- | ---: | --- |
| `assets/audio/climax/acceptance.wav` | 4.750 | `1eae27b6d41e20875e97c7127ee49e19e87611ac616873b5d2540321ed5e1487` |
| `assets/audio/climax/fear.wav` | 4.300 | `0c29e5a2a67241401922a83417e98af77d4da2fb9b1224eb6318cc3b89cd42fd` |
| `assets/audio/climax/slumber.wav` | 3.925 | `b9a21c2ceccd7e0f8e4b5fe4465e9a7642e28b1a026e45195ca17e07e17e3ef6` |
| `assets/audio/climax/sorrow.wav` | 3.875 | `8b9ba389106621f512d9f3c53f988a69ffb0a06fd5a5002ffeab091bf509f3df` |
| `assets/audio/climax/spite.wav` | 3.925 | `a8df488d0d9dc479a7ad532e8f43753a878edc1fa81cedc1478366ab05b0d3c2` |

## #150 无瑕镜像与失控对白（2026-11-10）

Boss复用已登记原始24骨晶体人形、手枪/短刃与56预切碎片，白晶Shader、打印环、护盾和超新星为本项目原创。皇冠复用#147简洁普通冠。原始GLB均未修改。

“你简直无药可救了！！”使用#147登记的官方Apache-2.0 Kokoro-82M-v1.1-zh标准女声 `zf_001` 离线生成，语速1.12，24kHz单声道PCM16，2.825秒。原桌面SAPI语音已完全替换，输出不标CC0，旧生成脚本显式拒绝执行。来源、模型哈希和全部参数见 [语音说明](../tools/cinematic/voice_assets.md)。

`assets/audio/climax/crown_breakdown.wav` SHA-256: `6c8c2003662b3e8d414949eb935a36172cbf5dc5c0c99e7ae7abef217481b828`。

## #176 怠惰程序声景（2026-11-10）

`audio/realms/realm_sound_bank.gd` 为项目原创数学音频生成器，使用仓库 MIT 许可；无外部采样或旧工程素材。暖音垫、钟摆、心跳、齿轮、秒针和延爆由正弦波、指数包络和私有固定种子噪声合成，运行时缓存 22050 Hz / PCM16 / 立体声；环境循环 4 秒、单次音效 0.8 秒。只发布生成代码，不新增音频二进制。生成源 SHA-256：`a901216c0ea0b1c8bf519a9304aaf8ead69089a67382038260facd287a9f3c92`。行为与听感验收边界见 [#176 证明](proof/issue-176/README.md)。

## #179 悲伤镜潭程序声景（2026-11-10）

`audio/realms/sorrow_sound_bank.gd` 为项目原创数学合成器，沿用仓库 MIT 许可；没有外部采样或旧工程素材。使用正弦共鸣、指数包络与私有 RNG（固定种子 179），缓存 22050 Hz / PCM16 / 单声道。雨声循环 4 秒；水钟 2.4 秒、回流水波 1.1 秒、泪晶喷射与滑水各 0.65 秒、玻璃碎响 0.42 秒、涉水 0.6 秒。生成代码 SHA-256：`19681f0238224a6a7761edccf4999a01fcea085ade2854094cec79718498dae3`。只发布代码，不新增音频二进制；触发/生命周期证据和人工听感未验收边界见 [#179 证明](proof/issue-179/README.md)。

## #170 光固化打印（2026-11-10）

打印网格、光锥、激光环、48 个 GPU 火星与 2.5 秒蜂鸣均为项目原创代码生成，遵循仓库 MIT 许可；未新增下载素材，原白晶人形、皇冠和语音原件不变。声音采用 780/1561 Hz 激光双音、118 Hz 步进振荡与 210 Hz 锁合音，复用 `ProceduralAudio` 的 PCM 输出。源文件 SHA-256：

| 文件 | SHA-256 |
| --- | --- |
| `levels/climax/print_projection.gd` | `5ec627e1d6c5df0c566fc2a0fe13b9527424814803e59a741e4df705888d2b1f` |
| `levels/climax/shaders/print_slice.gdshader` | `0453a5a741adfe42593a649ce80762664f2d60015a18de73f7caf7a110adbef4` |
| `levels/climax/shaders/print_projection.gdshader` | `000ee2fe28d125d5dd66b73cbe3da7b270fc1750501c84c55968a38aa662620c` |

## #168 四系晶屑（2026-11-10）

`assets/particles/crystal_burst.gd` 以平面法线八面体、程序圆环与 GPU 粒子生成琥珀、幽紫、绯红、苍蓝四系反馈。全部为本项目原创代码，遵循仓库 MIT 许可，无第三方模型或贴图。生成源 SHA-256：`69c5f09b2afd5e74389387380c7ad427faa8bed84c822dd4bc8b8740bd761ab1`。预建 48 个 emitter、每色 12 个，满池跳过视觉，不改变伤害。原生性能与截图采集开销的区分见 [#168 证明](proof/issue-168/README.md)。

## #169 镜潭与白色细雨（2026-11-10）

水面着色器、雨丝粒子场景、共享雨滴布局与运动着色器均为本项目原创代码和程序几何，由 Codex 协助实现；许可随项目代码，不新增第三方素材许可，也不另行标为 CC0。未从旧工程或其他游戏复制模型、纹理、音频；既有角色、普通皇冠及建筑资源保持原件。

| 文件 | 来源 / 许可 | SHA-256 |
| --- | --- | --- |
| `environments/sorrow/water_mirror.gdshader` | 本项目原创 / 随项目代码 | `80b0d3299f3c3ec6d3e432472bb69753148c65ddfbffeabd22ab9c0093c2312d` |
| `environments/sorrow/rain_motion.gdshader` | 本项目原创 / 随项目代码 | `ee29297909b03199b7e02a0dfedc949237849579be4d6cd14ca2b439a912dc90` |
| `environments/sorrow/rain_layout.gdshaderinc` | 本项目原创 / 随项目代码 | `0c2c8b8fd7f60e9f656a0c50ad0ee74afa0f643d324713b9ea68e80b08dbaecb` |
| `environments/sorrow/rain_particles.tscn` | 本项目原创 / 随项目代码 | `aec0583e9876053510e143059cd2bb25d367c61860b9535467ba98ab2def52b9` |

五张证明图片是 Godot 4.7.2 Forward+ 的真实悲伤第一房原生截图，包括固定视角、固定时钟的 SSR 开关对照；来源、完整图片 SHA-256、验证与边界见 [README](proof/issue-169/README.md) 和 [manifest](proof/issue-169/manifest.json)。

## #177 恐惧领域原创音频（2026-11-10）

`audio/realms/fear_sound_bank.gd` 为本项目原创数学合成源码，许可随项目代码，无外部采样或旧工程素材。源码 SHA-256：`95ccdfd4d5c17b3cee666d9e2d81be7b6b316bb1b03c873a5ce7228ebf1ac40b`。生成 22050 Hz、PCM16 双声道的深渊低音、锁定蜂鸣、瞬移相位声与晶面碎裂声；随机噪声使用固定局部种子。

`docs/proof/issue-177/abyss.wav`（4 秒）、`flaw-shatter.wav`（0.32 秒）、`phase.wav`（0.46 秒）是同源可复算的预听证据，来源/许可同上；完整文件 SHA-256、峰值、频率与声道分析见 [PCM 清单](proof/issue-177/pcm-analysis.json)。它们受现有 `docs/proof/.gdignore` 隔离，不作为运行时素材导入。波形检查不代表人工听感验收。

## #172 皇冠眩光与暗金金缮（2026-11-10）

两套 Shader 与 `KintsugiFlow` 均为本项目原创代码，由 Codex 协助实现，许可随项目代码；没有外部贴图、模型或新音频，未新增第三方许可或另标 CC0。金缮复用既有原身体的 CUSTOM0 真实边掩码、56 碎片、11 蒙皮部位与 24 骨，原 GLB 不变；皇冠仍为 #147 登记的普通皇冠。

| 文件 | 来源 / 许可 | SHA-256 |
| --- | --- | --- |
| `ui/shaders/blinding_glare.gdshader` | 本项目原创 / 随项目代码 | `e70f196bfd87109fa4093563bac9332b9ae3364eee12c412965607ff8052ffec` |
| `actors/player/shaders/kintsugi_gold.gdshader` | 本项目原创 / 随项目代码 | `e506acf78ce7041fcd8c3f3cfacdfc5c0e21905410b5a755504e1f44f00275ed` |
| `actors/player/kintsugi_flow.gd` | 本项目原创 / 随项目代码 | `ab63fb81977169ea6121b4789913c983b1b3b62880435e2953108cc3c6a23a53` |

五张原生证明由 Godot 4.7.2 Forward+ 直接捕获，包括皇冠等级对照、原身体金缮全身/接缝近景和真实皇冠投影；外部相机仅用于审阅。图像与验证日志哈希见 [SHA256SUMS](proof/issue-172/SHA256SUMS)，行为验证与独立无截图性能采样见 [README](proof/issue-172/README.md)。

## #171 接触光照与 ADS 景深（2026-11-10）

`environments/default_env.tres` 与 `actors/player/visuals/ads_focus.gd` 是本项目原创配置和代码，使用 Godot 内置 SSAO、SSIL 与 CameraAttributesPractical，不新增外部模型、纹理或音频素材。原始角色及普通皇冠素材保持原样。

[验证截图与参数](proof/issue-171/README.md) 来自本项目真实关卡的 Godot 4.7.2 Forward+ 原生运行，由测试场景保存；不是外部概念图或合成画面。

## #175 心象日记文案与界面证据（2026-11-10）

- 叙事源文件为 [`ui/codex/lore_entries.gd`](../ui/codex/lore_entries.gd)：本项目原创、AI 辅助撰写并审阅的虚构文案，包含五篇学术答辩手记与四组心魔双面档案。内容按 #175 和创作愿景编写，未摘录外部文章或使用第三方故事素材，不另声明 CC0。源文件 SHA-256：`08d8e808258394014a844aae8bea12cc3569673e69e380d77a5b57f8dd8c871e`。
- `LoreDiary` / `ArchiveReader` 的布局与控件为本项目原创实现，使用现有工程的界面与字体配置；本次没有新增下载字体、模型、贴图或配音。
- [`docs/proof/issue-175/`](proof/issue-175/) 的 16 张 PNG 来自 Godot 4.7.2 Forward+ 原生运行：14 张独立状态图由 `tests/lore_diary_proof.tscn` 生成，2 张生产入口图由 `tests/lore_modal_proof.tscn` 生成。全部使用隔离测试进度；图片用于布局/可达性验收，未伪称真实玩家的自然通关记录。
- 14 张独立图的逐文件 SHA-256 见 [screenshots.sha256](proof/issue-175/screenshots.sha256)；2 张生产图的字节数和 SHA-256 见 [production-screenshots.json](proof/issue-175/production-screenshots.json)。场景复用本项目既有资源，没有从 `../origin/` 导入素材；生成命令和人工审阅记录见 [README](proof/issue-175/README.md) 与 [集成证据](proof/issue-175/integration.md)。

## #178 愤怒熔炉程序音频（2026-11-10）

`audio/realms/wrath_sound_bank.gd` 为项目原创数学合成源码，沿用仓库 MIT 许可，无外部采样或旧工程素材。源码 SHA-256：`ee49ff76d223e2b65cbd09f0b322dfd6dc811b2803cf24eb6c62eddb5bc3b7c6`。22050 Hz / PCM16 / 立体声；环境或持续声循环 4 秒，重撞 1.1 秒，其他瞬态 0.75 秒。私有 RNG 种子 `17800 + String(kind).hash()`，以正弦、噪声滤波、指数包络及 tanh 软限幅产生蒸汽、金属断裂、冲锋、锯刃、撞墙和尖刺声音，不消耗玩法 RNG。

`docs/proof/issue-178/kiln.wav` 与 `wall-slam.wav` 为同源生成的预听证据；文件 SHA-256、PCM 峰值和低频分析见 [清单](proof/issue-178/pcm-analysis.json)。预听文件遵守既有 `docs/proof/.gdignore`，不成为运行时导入素材；自动波形与触发验证不代表人工听感验收。

## #180 皇冠处理与终局程序声景（2026-11-10）

`audio/crown/climax_sound_bank.gd` 为本项目原创数学合成，沿用仓库 MIT 许可，无外部采样、旧工程素材或新增 TTS。私有 RNG 固定种子 180；22050 Hz / PCM16 / 立体声。宽频爆碎 1.8 秒，熔金共鸣和各钢琴音 3.2 秒；钢琴以略微非谐和、独立衰减的弦泛音及锤击噪声合成 D4/A4/E5/D5。源码 SHA-256：`fc09e038014bcffb1c251743dea6d7aea0f251e07f60aad6987d89bb08a97c43`。

皇冠由 `audio/crown/crown_audio_filter.tres` 提供 300 Hz 高通、3500 Hz 低通、轻饱和、高架和 Godot 算法混响，模拟金属板质感，没有使用外部板式脉冲响应。配置 SHA-256：`7960029a43d9047bb52b45810053afab5f03693047894dd30573a8427de6bf5f`。自发光 0.5→16.5888 映射 wet 0.12→0.43、drive 0.04→0.22。

原有 Crown/climax 中文 WAV 共 **23** 个保持字节不变，来源/许可沿用 #147–150 登记，逐文件核验见 [原始声音清单](proof/issue-180/original-voice-sha256.json)。`docs/proof/issue-180/audio/` 的 crown_soft/blazing 是复用已授权原始台词经真实 Godot DSP 录制的48kHz双声道预听；shatter/gold_flow/piano 是上述合成器直接导出的22.05kHz双声道 PCM。五个文件的 SHA-256、峰值及频率记录见 [分析](proof/issue-180/audio-analysis.json)，遵守既有 `.gdignore`，均不是运行时新增依赖；处理后语音不重新标为 MIT 或 CC0。自动检查不代表人工听感验收。

## #205 Boss试玩修订与坠落恢复（2026-11-11）

`SpireEruption` 的晶刺与预警环为Godot内置几何和本项目原创代码，沿用项目MIT许可，无新下载模型、贴图、音频或旧工程素材。悲伤攻击波复用既有几何，统一蓝色材质。

四张证据是Godot4.7.2 Forward+真实渲染，由测试场景保存PNG后用Godot转存JPEG（质量0.84，无重绘）；PNG保留本机。晶刺图使用临时俯视审阅相机，其余为生产第一人称。图片使用项目既有已登记素材，来源/许可沿用原登记，不另标CC0。

| 文件（`docs/proof/realm-balance/`） | 内容 | SHA-256 |
| --- | --- | --- |
| `wrath-volley.jpg` | 实际三轮齐射 | `ed31ea6eef3e73abc2cfc0a6672fc2364f8ffaed38a58fb78e5e8599e0ccb79e` |
| `wrath-eruption-warning.jpg` | 三个真实地面预警圈 | `02a57a8c4c00cea1bda1f8167d29f1edd96bd8001ba4914463241847bda40caa` |
| `sorrow-blue-wave.jpg` | 哀嚎者蓝色扩散攻击波 | `dfdbc021bc48639ec796694995f04ed5b4022ff17ad47e57a7da02bdcd50c852` |
| `fall-recovered.jpg` | 实际坠落后70生命和恢复提示 | `166fadcecb1bcb039190e3f61de18df4111e5d8b6c6d43ac2e5168c17c3db84f` |

完整来源、复现方法、日志与字节数核对见[证明说明](proof/realm-balance/README.md)和[清单](proof/realm-balance/validation.json)。

## #207 正式领域红边与连续雨底（2026-11-11）

`audio/realms/sorrow_sound_bank.gd` 为#179已有原创数学合成的修订，沿用项目MIT许可，无外部采样；雨底修订阶段只替换rain路径，其他六种音色PCM字节不变。该阶段源码SHA-256：`09fc455ee26ecbcaeec90a2936d144a5c42b8a1b8381de4d8317ad6e45a1d85b`。旧登记及旧证明保留历史。

`docs/proof/hit-rain-shuffle/audio/` 的两个4秒/22050Hz/PCM16单声道WAV由实际音库导出，仅供对比试听，受 `docs/proof/.gdignore` 隔离，不增加运行时依赖；来源/许可同上述原创代码。`rain-before.wav` SHA256=`ec805e38563381ec11cdd28563db5e17329ac76baa5f1b121c4081648d2d54ae`，`rain-after.wav` SHA256=`8a43c9bbd861a325943ee6382fb7503fc771fa55911614a25aa269a0a32edf33`。

`fear-red-edge.jpg` 与 `sorrow-red-edge.jpg` 是真实生产领域受击后的Godot4.7.2 Forward+截图；原生PNG由Godot转存JPEG0.84，无重绘，PNG保留本机。使用项目既有已登记素材，来源/许可沿用原登记，不另标CC0。SHA256分别为 `b1bd15170bb00686c81f30447081ed781e078060ba3dd074307737ebadfb7294` / `31a99b2e662765d932b8c1f0daac0c2fe0c7574a11faab40c7b69757613f9696`。

红边组件复用项目既有 `damage_vignette.gdshader`，未下载模型、贴图、字体、声音，也未从origin导入素材。复现、数值、局限及完整文件校验见[本轮证明](proof/hit-rain-shuffle/README.md)与[清单](proof/hit-rain-shuffle/validation.json)。

## #207 涉水原创音色续改（2026-11-11）

用户最终选择参考“水波2”风格制作自己的声音。`_motion_water` 为项目原创数学合成、沿用项目代码的MIT登记；没有用户录音采样、裁剪或混入，未从origin或第三方音库复制数据。原创涉水初版 `audio/realms/sorrow_sound_bank.gd` SHA256=`480e97397498c77b8330515e9d5d8decb811a4250275a6dae2d73edfa2a9970c`。

`docs/proof/sorrow-water-audio/audio/` 中 `step-before.wav` 是旧项目原创合成的对照；`step-after.wav`、`slide-after.wav`、`walk-preview.wav`均由新原创生成器导出或叠加，来源/许可同上述代码，仅作试听，不是运行时素材。代码、参数、生成方式与逐文件SHA256见[证明说明](proof/sorrow-water-audio/README.md)及[清单](proof/sorrow-water-audio/validation.json)。参考录音与其本地派生片段不在本PR提交树或祖先历史中，不赋予它们新的许可。

### 同日轻柔版

继续降低原创涉水声的增益与播放电平，增加高频平滑和更缓的起止；来源/许可沿用上述原创代码登记，无新第三方资产。当前音库源码SHA256=`29c69c68c0f5c8bf0a1a7989e772e401e7fa08574c8f0713e6ad6f69a7b94baa`。`docs/proof/sorrow-water-soft/audio/` 的3份WAV均为当前原创生成器的导出/六步叠加，未归一化，仅供试听，完整参数与SHA256见[轻柔版证明](proof/sorrow-water-soft/README.md)。

## Pride 皇冠 VoxCPM2 原创语音替换与局内干声化（2026-11-22）

17 条 Pride 皇冠中文语音（开场 5 条、随行 11 条、终局破防 1 条）由开源模型 **`openbmb/VoxCPM2`**（Apache-2.0 许可）离线合成替换原 Kokoro `zf_001` 占位；其余 6 条非皇冠语音（`interview.wav` 与 5 条终局主角心声）保留原 Kokoro `zm_010` 资产不变。音色来自纯文本原创 Voice Design 母带 `quiet_01`（seed `107`，非任何真人或商业角色克隆；母带 SHA-256：`25e3b63eeb9bc918e1bd7bc0c28032019171b5e5284266f60777cad02e363a77`），经逐句人工试听验收后无损降采至 `24 kHz / 单声道 / PCM16 WAV`（峰值归一化 `0.92`、首尾 `120/180 ms` 留白）。游戏内 `CrownVoiceDSP` 现仅在开场序列启用，局内随行与终局破防改用纯干声。

| 文件 | 时长 | SHA-256 |
| --- | :---: | --- |
| `assets/audio/crown/opening/wake.wav` | 6.060s | `af335049c5fdadc04d0b32b415232ea638fbb9b05e895aa8612f16a8c095f40d` |
| `assets/audio/crown/opening/care.wav` | 7.500s | `4d41753773941a1e742453a2325e5e56aebc311da8f2a05e9d39b26872ae5c83` |
| `assets/audio/crown/opening/obstacle.wav` | 4.780s | `5c37d976ce5d3ac30dc1cadb891b0b4cf8cc08da8e6543fbdb354fe5de9f0f6c` |
| `assets/audio/crown/opening/better.wav` | 4.620s | `dabf756a5aa4a52b717d29e19b73e2ab27c800701ae3ce9543e607747cfb4471` |
| `assets/audio/crown/opening/invitation.wav` | 8.620s | `f8161f026e3f71f9a875707491f395f3ca7a0217a62610fd5d9cd3bf6d4c9460` |
| `assets/audio/crown/dynamic/first.wav` | 6.540s | `e2efe9d548360e4718aa3034e61382334abd396cc70b6b94a20080324fb09c46` |
| `assets/audio/crown/dynamic/early.wav` | 7.180s | `661d598571728bace506bc0d497b79ef9373ee3dd2cbfe7491f90253e55261ae` |
| `assets/audio/crown/dynamic/early_abyss.wav` | 8.300s | `57c9d6d8aed59ff488689b39e69ecf296601b8783cdac666b845f3a5a00eb2fa` |
| `assets/audio/crown/dynamic/deep.wav` | 5.420s | `923ed64b4e70e2a86dacd7a4abc06a86b0aecb2a20290cdc0ce9eb488545e72c` |
| `assets/audio/crown/dynamic/deep_abyss.wav` | 6.860s | `8a3880b8b75d14b2690d4f9c48e9be3dcb66353e8bddb2bd39db372c991db4cf` |
| `assets/audio/crown/dynamic/veteran.wav` | 4.140s | `3c6e5202787630c76d6f754d2ddc7ea597e37e527c3fc266d489151b04431784` |
| `assets/audio/crown/dynamic/veteran_abyss.wav` | 3.980s | `2a5685d29a8f17aad1573e0709c346ceae4c949901ea222c917b7bfbaeba6a4f` |
| `assets/audio/crown/dynamic/floor2.wav` | 5.580s | `f3b418eafbe00fe1fa9b6e6396c29c141646d4a82069ba4c61609e60404bbc6f` |
| `assets/audio/crown/dynamic/floor3.wav` | 6.220s | `5f868ca42a8b6573ab06696971cbe0ad1bad2954300826ea01c509f0a17fe9da` |
| `assets/audio/crown/dynamic/floor4.wav` | 6.700s | `b638859ba18ee1139450da6f720b99347e1cb880c81255996ddb79cec140b598` |
| `assets/audio/crown/dynamic/floor5.wav` | 8.460s | `6ba0d5e73a1761cba2bb272cc5a48b4f9aec2272ec90b4c923b598f25c047b5c` |
| `assets/audio/climax/crown_breakdown.wav` | 4.140s | `04498ef5694c1fddd2f15210bd792c078aafc33ac623e69e2563d77e3492dc1f` |

## 2026-12-13 悲伤敌人试作

`actors/enemy/sorrow/vigil_regalia.gd` 与 `vigil_finish.gdshader` 为项目原创几何、动画与材质，挂在现有晶体骨架上。包含负钟人的丧钟、肩轭、手钟和送灯人的莲灯、折翼、礼服及两者的泪面。沿用项目许可，没有引入外部素材。[实机截图](proof/sorrow-vigil/README.md) 来自本项目 Godot 渲染。

## 2026-12-24 皇冠按刚击败 Boss 动态结算语音补录

为适配四域随机顺序，皇冠层间语音改为按上一层刚击败 Boss ID 动态触发（恐惧复用 `floor2.wav`、悲伤复用 `floor4.wav`、四域全清进返程走廊复用 `floor5.wav`，移除固定顺序预告句 `floor3.wav`）。新增 2 条结算台词由同一开源模型 **`openbmb/VoxCPM2`**（Apache-2.0 许可）离线克隆同源原创母带 `quiet_01`（seed `107`，非任何真人或商业角色克隆；母带 SHA-256：`25e3b63eeb9bc918e1bd7bc0c28032019171b5e5284266f60777cad02e363a77`）合成，无损降采导出 `24 kHz / 单声道 / PCM16 WAV`（峰值归一化 `0.92`、0 削波、首尾 `120/180 ms` 静音留白），参数与校验信息同步登记于 [`tools/cinematic/voice_assets_manifest.json`](../tools/cinematic/voice_assets_manifest.json)。仅分发生成 WAV，不分发模型权重，不标为 CC0。

| 文件 | 对应 Boss | 时长 | SHA-256 |
| --- | --- | :---: | --- |
| `assets/audio/crown/dynamic/defeated_sloth.wav` | Sloth（怠惰） | 5.580s | `f05d736ea097a8a41e6e6b141f469aa990b0ff1d8c625290c51ba4a965f0ef9e` |
| `assets/audio/crown/dynamic/defeated_wrath.wav` | Wrath（暴怒） | 5.420s | `6a128f448aaeede4239d35abd374bff7fe6ea83e89c0d65b3a8ba58aaae3bc3a` |
