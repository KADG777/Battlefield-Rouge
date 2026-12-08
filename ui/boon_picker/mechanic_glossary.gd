class_name MechanicGlossary
extends RefCounted
## Unified two-layer boon/rift/hammer copy and verified combat mechanic glossary.
## All numbers are grounded in buffs/effects/*.gd, components/status/*.gd,
## buffs/boon_manager.gd, buffs/effects/rift_manager.gd, and weapons/weapon_hammer_catalog.gd.

const HL_SLOTH := "d4b886"
const HL_FEAR := "b8a4e0"
const HL_WRATH := "df9498"
const HL_SORROW := "8ec0e6"
const HL_PRIDE := "d8dee8"
const HL_DUAL := "dec69a"
const HL_CURSE := "e69ea4"
const HL_BLESSING := "d4c096"
const HL_HAMMER := "d4bc92"
const HL_NUM := "efe6d5"

## Verified mechanic glossary entries. Each entry carries exact code-backed rules and numbers.
const TERMS: Dictionary = {
	&"clock": {
		"id": &"clock",
		"name": "琥珀时钟",
		"tag": "怠惰核心",
		"accent": Color("9a7946"),
		"rim": Color("d4b886"),
		"body": "命中挂载时钟，默认 [b][color=#efe6d5]1.5s[/color][/b] 后在 [b][color=#efe6d5]3m[/color][/b] 内爆出 [b][color=#efe6d5]60[/color][/b] 伤；带钟移速 [b][color=#d4b886]-40%[/color][/b]（重击 -70%），期间每补一枪额外叠加 [b][color=#efe6d5]+25[/color][/b] 爆伤。",
	},
	&"time_field": {
		"id": &"time_field",
		"name": "滞时 / 冻结",
		"tag": "怠惰控制",
		"accent": Color("9a7946"),
		"rim": Color("d4b886"),
		"body": "压低敌人时间流速（琥珀球 4.5m 内仅敌人降至 [b][color=#efe6d5]0.45×[/color][/b]；时滞场域与永恒停滞同时减速/冻结敌弹）。首领硬控 12s 内递减 [b][color=#d4b886]1.0×→0.5×→0.25×→免疫[/color][/b]（单次上限 2s），软控下限 0.45×。",
	},
	&"panic": {
		"id": &"panic",
		"name": "发慌 / 弱点",
		"tag": "恐惧核心",
		"accent": Color("6e5a94"),
		"rim": Color("b8a4e0"),
		"body": "命中令敌人发慌 [b][color=#efe6d5]4s[/color][/b] 并显露紫色弱点面；命中弱点必暴击（基础 [b][color=#efe6d5]200%[/color][/b]，凝视穿刺 [b][color=#efe6d5]260%[/color][/b]）；持有「枪·凝视穿刺」枪击打碎且目标存活时弱点移至后背。",
	},
	&"decoy": {
		"id": &"decoy",
		"name": "战栗残影",
		"tag": "恐惧诱饵",
		"accent": Color("6e5a94"),
		"rim": Color("b8a4e0"),
		"body": "冲刺留存 [b][color=#efe6d5]2s[/color][/b] 假身吸引 [b][color=#efe6d5]16m[/color][/b] 内敌人集火；假身碎裂时使 [b][color=#efe6d5]6m[/color][/b] 内敌人发慌 [b][color=#efe6d5]4s[/color][/b]。",
	},
	&"pulse_mark": {
		"id": &"pulse_mark",
		"name": "惊惧破绽",
		"tag": "恐惧脉冲",
		"accent": Color("6e5a94"),
		"rim": Color("b8a4e0"),
		"body": "裂瞳追猎梭命中挂载 [b][color=#efe6d5]6s[/color][/b] 破绽与弱点面：弱点暴击率 [b][color=#b8a4e0]+25%[/color][/b]，击杀返还 [b][color=#efe6d5]50%[/color][/b] PULSE 冷却。",
	},
	&"wall_slam": {
		"id": &"wall_slam",
		"name": "撞墙爆裂",
		"tag": "暴怒核心",
		"accent": Color("964044"),
		"rim": Color("df9498"),
		"body": "强击退撞击墙体触发 [b][color=#efe6d5]60[/color][/b] 伤与 [b][color=#efe6d5]3m[/color][/b] 溅射（副目标半伤）；持有「连锁震荡」撞击同伴或「灾厄怒潮」滞空亦可引爆。",
	},
	&"shrapnel": {
		"id": &"shrapnel",
		"name": "熔岩余烬 / 尖刺",
		"tag": "暴怒破盾",
		"accent": Color("964044"),
		"rim": Color("df9498"),
		"body": "撞墙或熔核爆裂会散射穿透尖刺或留存灼烧余烬，熔核破片弹对精英晶盾造成 [b][color=#efe6d5]1.5×[/color][/b] 破盾伤害。",
	},
	&"frenzy": {
		"id": &"frenzy",
		"name": "狂潮 / 死斗",
		"tag": "暴怒强化",
		"accent": Color("964044"),
		"rim": Color("df9498"),
		"body": "沸腾狂潮击杀 4s 内叠层（最高 [b][color=#efe6d5]5[/color][/b] 层，满层移速与刀速 [b][color=#efe6d5]×1.5[/color][/b] 且霸体）；死斗本能在 30% 血时增伤达 [b][color=#efe6d5]+60%[/color][/b]。",
	},
	&"splash": {
		"id": &"splash",
		"name": "水波 / 溶蚀",
		"tag": "悲伤核心",
		"accent": Color("476e94"),
		"rim": Color("8ec0e6"),
		"body": "枪/刀/脉冲施加溶蚀（最高 [b][color=#efe6d5]5[/color][/b] 层、持续 [b][color=#efe6d5]5s[/color][/b]）：每层使目标承伤 [b][color=#8ec0e6]+10%[/color][/b]，每 [b][color=#efe6d5]0.5s[/color][/b] 跳 [b][color=#efe6d5]4×层数[/color][/b] 基础伤（受自身增伤，5 层单跳 [b][color=#efe6d5]30[/color][/b] 伤）；水波击杀或 ≥2 层死亡掉泪晶。",
	},
	&"tear_crystal": {
		"id": &"tear_crystal",
		"name": "泪晶 / 泪爆",
		"tag": "悲伤蓄能",
		"accent": Color("476e94"),
		"rim": Color("8ec0e6"),
		"body": "拾取泪晶回 [b][color=#efe6d5]25[/color][/b] 护盾并蓄能（满 [b][color=#efe6d5]3[/color][/b] 颗）；蓄满后下一发水波升级为「泪爆」，半径 [b][color=#8ec0e6]×2.0[/color][/b]、倍率 [b][color=#8ec0e6]×2.5[/color][/b]。",
	},
	&"dual_resonance": {
		"id": &"dual_resonance",
		"name": "双重共鸣",
		"tag": "跨系联动",
		"accent": Color("a88954"),
		"rim": Color("dec69a"),
		"body": "需同时装配两系核心槽才进入发牌池；联动双系机制触发跨流派爆发，不占用核心槽位。",
	},
	&"pride_edict": {
		"id": &"pride_edict",
		"name": "皇冠律令",
		"tag": "中立强化",
		"accent": Color("9fa6b3"),
		"rim": Color("d8dee8"),
		"body": "中立效率强化，不占用四心魔核心主动槽，可由心智共振继续强化等级。",
	},
	&"pulse_slot": {
		"id": &"pulse_slot",
		"name": "PULSE [C] 脉冲槽",
		"tag": "独立主动",
		"accent": Color("667185"),
		"rim": Color("cdd3de"),
		"body": "独立 [b][color=#efe6d5]C[/color][/b] 键主动脉冲技能槽（基础冷却 [b][color=#efe6d5]7–9s[/color][/b]）；新脉冲会替换已装配的脉冲核心。",
	},
	&"rift_curse": {
		"id": &"rift_curse",
		"name": "临时失控诅咒",
		"tag": "裂隙代价",
		"accent": Color("b84448"),
		"rim": Color("e69ea4"),
		"body": "签下契约立即生效，每清完 1 场普通战斗或中 Boss 房减少 1 格计数；正式首领房、商店、静息室与裂隙室不消耗倒计时。",
	},
	&"rift_blessing": {
		"id": &"rift_blessing",
		"name": "永久底层赐福",
		"tag": "裂隙蜕变",
		"accent": Color("a88954"),
		"rim": Color("d4c096"),
		"body": "诅咒倒计时归零后负面自动解除，立即永久蜕变为底层数值强化，不占用任何心魔核心槽。",
	},
	&"hammer_reforge": {
		"id": &"hammer_reforge",
		"name": "武器形态重铸",
		"tag": "重铸规则",
		"accent": Color("947647"),
		"rim": Color("d4bc92"),
		"body": "直接改写当前主武器的弹道、右键功能或装填循环；单局每把武器至多装配 [b][color=#efe6d5]2[/color][/b] 枚重铸锤。",
	},
	&"hammer_exclusive": {
		"id": &"hammer_exclusive",
		"name": "互斥锁定",
		"tag": "重铸冲突",
		"accent": Color("b84448"),
		"rim": Color("e69ea4"),
		"body": "同一互斥对的两枚重铸锤改写相同武器模组；装配其中一枚后，另一枚将不再出现在本局池中。",
	},
}

## Concise 1-line headlines & exact term bindings for all authored Boons.
## Format: boon_id -> { "line": String (with {h}..{/h} for accent highlight and {n}..{/n} for bright number), "terms": Array[StringName] }
const BOON_COPY: Dictionary = {
	# --- SLOTH (13) ---
	"sloth_gun_pulse": {
		"line": "命中挂{h}琥珀时钟{/h}（减速 {n}-40%{/n}），{n}1.5s{/n} 后炸 {n}60{/n} 伤，每补一枪 {n}+25{/n} 伤",
		"terms": [&"clock"],
	},
	"sloth_blade_cleave": {
		"line": "挥刀挂{h}时钟{/h}或直接引爆已有钟（伤害 {n}×1.5{/n}），挥刀期间霸体",
		"terms": [&"clock"],
	},
	"sloth_dash_ripple": {
		"line": "冲刺起落点留 {n}2.5m{/n} 光环{h}定身 1s{/h} 并挂钟；落地站定 {n}0.5s{/n} 后下击 {n}+50%{/n}",
		"terms": [&"clock", &"time_field"],
	},
	"sloth_pulse_amber": {
		"line": "按 {n}C{/n} 展开 {n}4.5m{/n} {h}滞时场{/h}（流速 {n}0.45×{/n}）并立挂{h}时钟{/h}，冷却 {n}9s{/n}",
		"terms": [&"pulse_slot", &"time_field", &"clock"],
	},
	"sloth_inertia": {
		"line": "敌人带{h}时钟{/h}期间承受的伤害，按 {n}1.5×{/n} 累加进最终钟爆",
		"terms": [&"clock"],
	},
	"sloth_resonance": {
		"line": "{h}时钟{/h}爆炸半径扩至 {n}4.8m{/n}，炸死敌人原地触发等伤二次爆炸",
		"terms": [&"clock"],
	},
	"sloth_stillness": {
		"line": "原地站定 {n}1.2s{/n} 后承伤 {n}-40%{/n}，换弹速度 {n}×2{/n}",
		"terms": [&"clock"],
	},
	"sloth_reload": {
		"line": "空匣重组期间未受击，补满瞬间额外获得 {n}+35{/n} 护盾",
		"terms": [&"clock"],
	},
	"sloth_heavy_beat": {
		"line": "每 {n}1.5s{/n} 蓄满重击，挂上的{h}时钟{/h}减速由 -40% 深化至 {n}-70%{/n}",
		"terms": [&"clock"],
	},
	"sloth_drowsy": {
		"line": "带{h}时钟{/h}的敌人开火时，射出的敌弹飞行速度 {n}减半{/n}",
		"terms": [&"clock", &"time_field"],
	},
	"sloth_descent": {
		"line": "攻击带{h}时钟{/h}目标暴击率 {n}+25%{/n}，钟爆使 {n}3m{/n} 内敌人昏睡 {n}1s{/n}",
		"terms": [&"clock", &"time_field"],
	},
	"sloth_time_field": {
		"line": "场上 ≥{n}2{/n} 敌带{h}时钟{/h}时全敌与敌弹 {h}滞时{/h} {n}×0.8{/n}，冲刺充能 {n}+50%{/n}",
		"terms": [&"clock", &"time_field"],
	},
	"sloth_eternal": {
		"line": "钟爆击杀精英或 {n}3s{/n} 内三连杀，全场敌人与敌弹{h}冻结{/h} {n}2s{/n}",
		"terms": [&"clock", &"time_field"],
	},

	# --- FEAR (13) ---
	"fear_gaze_pierce": {
		"line": "命中令敌人{h}发慌{/h} {n}4s{/n}，命中{h}弱点{/h}造成 {n}260%{/n} 暴击并转移弱点至后背",
		"terms": [&"panic"],
	},
	"fear_flash_backstab": {
		"line": "刀速 {n}+30%{/n}，背刺/{h}弱点{/h}必暴击；弹反引爆全场弱点（每处 {n}35{/n} 伤）",
		"terms": [&"panic"],
	},
	"fear_tremor_decoy": {
		"line": "冲刺留 {n}2s{/n} {h}残影{/h}吸引 {n}16m{/n} 仇恨，碎裂令 {n}6m{/n} 内敌人{h}发慌{/h} {n}4s{/n}",
		"terms": [&"decoy", &"panic"],
	},
	"fear_pulse_shuttle": {
		"line": "按 {n}C{/n} 发射自导飞梭造成 {n}45{/n} 伤并挂 {n}6s{/n} {h}惊惧破绽{/h}，冷却 {n}7s{/n}",
		"terms": [&"pulse_slot", &"pulse_mark", &"panic"],
	},
	"fear_distant_terror": {
		"line": "弹速 {n}+50%{/n}，远程命中（{n}12→36m{/n}）使{h}弱点{/h}暴伤最高提升 {n}+75%{/n}",
		"terms": [&"panic"],
	},
	"fear_paranoia": {
		"line": "{h}发慌{/h}敌人开火有 {n}35%{/n} 概率弹道无伤化并转向视野内最近存活同伴",
		"terms": [&"panic"],
	},
	"fear_sixth_sense": {
		"line": "视野外受袭边缘预警，致命一击有 {n}35%{/n} 概率免伤并后撤 {n}3m{/n}",
		"terms": [&"panic"],
	},
	"fear_fracture_spread": {
		"line": "打爆一处{h}弱点{/h}时，{n}8m{/n} 内最近 {n}2{/n} 名敌人同步{h}发慌{/h} {n}4s{/n}",
		"terms": [&"panic"],
	},
	"fear_every_shadow": {
		"line": "生命低于 {n}50%{/n} 时：移速 {n}×1.25{/n}、暴击率 {n}+20%{/n}、冲刺充能 {n}×1.4{/n}",
		"terms": [&"panic"],
	},
	"fear_exposed_terror": {
		"line": "敌人{h}弱点{/h}面积扩大 {n}1.5×{/n}，反弹弹与范围伤害命中弱点必暴击",
		"terms": [&"panic"],
	},
	"fear_final_execution": {
		"line": "对血量 <{n}35%{/n} 且{h}发慌{/h}的敌人打弱点必暴击，倍率升至 {n}5.0×{/n}",
		"terms": [&"panic"],
	},
	"fear_abyssal_blindness": {
		"line": "打爆{h}残影{/h}或{h}弱点{/h}时喷出紫光，令 {n}8m{/n} 内敌人定身 {n}2s{/n}",
		"terms": [&"panic", &"decoy"],
	},
	"fear_panoptic_dread": {
		"line": "所有敌人永久{h}发慌{/h}且前后双弱点，碎弱点发射 {n}35{/n} 伤必暴追踪晶",
		"terms": [&"panic"],
	},

	# --- WRATH (13) ---
	"wrath_gun_cannon": {
		"line": "子弹命中强{h}击退{/h}（{n}×2.5{/n}）促发{h}撞墙爆裂{/h}，跳弹增伤 {n}+60%{/n}",
		"terms": [&"wall_slam"],
	},
	"wrath_blade_sweep": {
		"line": "挥刀范围 {n}+50%{/n}，命中强{h}击退{/h}（{n}×3.0{/n}）并触发{h}撞墙爆裂{/h}",
		"terms": [&"wall_slam"],
	},
	"wrath_dash_ram": {
		"line": "冲刺撞敌以 {n}×3.0{/n} 击退砸向墙体并晕 {n}0.8s{/n}，冲刺期间霸体",
		"terms": [&"wall_slam"],
	},
	"wrath_pulse_shrapnel": {
		"line": "按 {n}C{/n} 投出 {n}5m{/n} 破片弹造成 {n}70{/n} 伤（{n}1.5×{/n} 破盾）并散落 {n}4{/n} 簇余烬，冷却 {n}8s{/n}",
		"terms": [&"pulse_slot", &"shrapnel", &"wall_slam"],
	},
	"wrath_shrapnel": {
		"line": "敌人{h}撞墙爆裂{/h}时扇形迸射 {n}5{/n} 枚穿透{h}熔岩尖刺{/h}（覆盖 ±80°）",
		"terms": [&"wall_slam", &"shrapnel"],
	},
	"wrath_retaliation": {
		"line": "受击弹开 {n}4m{/n} 内敌人，并在随后 {n}3s{/n} 内伤害 {n}×1.4{/n}",
		"terms": [&"wall_slam"],
	},
	"wrath_desperation": {
		"line": "生命越低伤害越高，血量降至 {n}30%{/n} 时全伤害提升至 {n}+60%{/n}",
		"terms": [&"frenzy"],
	},
	"wrath_reload": {
		"line": "空匣重组期间受击立即完成换弹，整匣子弹伤害 {n}×2.0{/n}",
		"terms": [&"frenzy"],
	},
	"wrath_crusher": {
		"line": "{h}撞墙爆裂{/h}伤害 {n}×1.8{/n}（{n}60→108{/n}），墙面留存 {n}3s{/n} 灼烧余烬",
		"terms": [&"wall_slam", &"shrapnel"],
	},
	"wrath_chain": {
		"line": "被击飞敌人撞到同伴时，双方同吃满额{h}撞墙{/h}伤并共晕 {n}0.8s{/n}",
		"terms": [&"wall_slam"],
	},
	"wrath_breaker": {
		"line": "精英可被推飞，{h}撞墙{/h}直接粉碎晶盾并追加 {n}250%{/n} 真实伤害",
		"terms": [&"wall_slam"],
	},
	"wrath_frenzy": {
		"line": "击杀 {n}4s{/n} 内叠层（最高 {n}5{/n} 层），满层移速与刀速 {n}×1.5{/n} 且霸体",
		"terms": [&"frenzy"],
	},
	"wrath_cataclysm": {
		"line": "击飞满 {n}0.16s{/n} 半空自动引爆升地刺，再次击退同步引爆所有在飞敌人",
		"terms": [&"wall_slam", &"shrapnel"],
	},

	# --- SORROW (13) ---
	"sorrow_gun_needles": {
		"line": "命中在目标处炸开 {n}6.5m{/n} {h}水波{/h}，溅射 {n}35%{/n} 伤并叠加{h}溶蚀{/h}",
		"terms": [&"splash", &"tear_crystal"],
	},
	"sorrow_blade_tide": {
		"line": "挥刀扫出水幕清除敌弹，并炸开 {n}9m{/n} {h}水波{/h}溅射 {n}40%{/n} 伤害",
		"terms": [&"splash", &"tear_crystal"],
	},
	"sorrow_dash_ribbon": {
		"line": "冲刺落点炸开 {n}5.2m{/n} {h}水波{/h}（基数 {n}40×30% = 12{/n} 伤，不直接挂溶蚀）",
		"terms": [&"splash", &"tear_crystal"],
	},
	"sorrow_pulse_surge": {
		"line": "按 {n}C{/n} 扫出 {n}7m{/n} 水浪消弹并造成 {n}40{/n} 伤，施加潮湿与 {n}2{/n} 层{h}溶蚀{/h}，冷却 {n}7.5s{/n}",
		"terms": [&"pulse_slot", &"splash", &"tear_crystal"],
	},
	"sorrow_echo": {
		"line": "每拾取一颗{h}泪晶{/h}，脚下炸开 {n}4m{/n} {h}水波{/h}（基数 {n}40×20% = 8{/n} 伤）",
		"terms": [&"tear_crystal", &"splash"],
	},
	"sorrow_gravity": {
		"line": "{h}泪晶{/h}自动飞向玩家，每拾取一颗下发{h}水波{/h}伤 {n}+10%{/n}（最高 {n}5{/n} 层）",
		"terms": [&"tear_crystal", &"splash"],
	},
	"sorrow_buffer": {
		"line": "{h}水波{/h}单次扫中 ≥{n}2{/n} 敌回复 {n}5{/n} 生命，每多一名额外 {n}+3{/n} 生命",
		"terms": [&"splash"],
	},
	"sorrow_pressure": {
		"line": "被{h}水波{/h}命中的敌人立即额外叠加 {n}+2{/n} 层{h}溶蚀{/h}",
		"terms": [&"splash"],
	},
	"sorrow_shards": {
		"line": "{h}泪爆{/h}落地追加 {n}3m{/n}、{n}45{/n} 伤二次水爆，并附加 {n}+2{/n} 层{h}溶蚀{/h}",
		"terms": [&"tear_crystal", &"splash"],
	},
	"sorrow_suffocation": {
		"line": "{h}水波{/h}对已带{h}溶蚀{/h}层的敌人额外造成 {n}+40%{/n} 伤害",
		"terms": [&"splash"],
	},
	"sorrow_flood": {
		"line": "{h}水波{/h}半径 {n}×1.6{/n}，每个命中目标再连锁炸开 {n}4.5m{/n}（至多 2 层）",
		"terms": [&"splash"],
	},
	"sorrow_mercy": {
		"line": "每层{h}泪晶{/h}蓄能减伤 {n}-6%{/n}（满 {n}-18%{/n}），护盾以 {n}2/s{/n} 持续回至 {n}35{/n}",
		"terms": [&"tear_crystal"],
	},
	"sorrow_abyss": {
		"line": "{h}水波{/h}击杀留下 {n}20s{/n} 水潭（至多 {n}6{/n} 片），潭内每 {n}0.5s{/n} 叠 {n}+1{/n} 层{h}溶蚀{/h}",
		"terms": [&"splash"],
	},

	# --- PRIDE (12) ---
	"pride_blade_cyclone": {
		"line": "意志短刃挥刀速度 {n}+25%{/n}",
		"terms": [&"pride_edict"],
	},
	"pride_cadence_leap": {
		"line": "冲刺最大充能次数 {n}+1{/n}",
		"terms": [&"pride_edict"],
	},
	"pride_efficient_recovery": {
		"line": "受击后 {n}2s{/n} 内造成伤害，夺回本次损血的 {n}30%{/n}",
		"terms": [&"pride_edict"],
	},
	"pride_flawless_bounty": {
		"line": "单房无伤清场额外获得 {n}+45{/n} 思绪尘与 {n}+10{/n} 生命上限",
		"terms": [&"pride_edict"],
	},
	"pride_flow_cadence": {
		"line": "击杀后 {n}3.5s{/n} 内移速 {n}+20%{/n}、后坐力 {n}-40%{/n}（击杀刷新）",
		"terms": [&"pride_edict"],
	},
	"pride_frugal_ledger": {
		"line": "每次进入新房间自动获得 {n}+25{/n} 思绪尘",
		"terms": [&"pride_edict"],
	},
	"pride_hyper_conduit": {
		"line": "{h}PULSE（C 键）{/h} 冷却时间 {n}-22%{/n}",
		"terms": [&"pride_edict", &"pulse_slot"],
	},
	"pride_instant_mag": {
		"line": "主武器晶体重组换弹速度 {n}+35%{/n}",
		"terms": [&"pride_edict"],
	},
	"pride_momentum_verdict": {
		"line": "额外移动速度的 {n}80%{/n} 转化为全伤害加成",
		"terms": [&"pride_edict"],
	},
	"pride_overclock_trigger": {
		"line": "主武器射击速率 {n}+15%{/n}",
		"terms": [&"pride_edict"],
	},
	"pride_precision_salvage": {
		"line": "冲刺极限擦弹或穿越敌弹时，立即回复 {n}40%{/n} 弹匣",
		"terms": [&"pride_edict"],
	},
	"pride_swift_stride": {
		"line": "基础移动速度 {n}+15%{/n}",
		"terms": [&"pride_edict"],
	},

	# --- DUAL (6) ---
	"dual_frozen_paranoia": {
		"line": "静止或开镜时 {n}8°{/n} 瞄准锥内敌移速 {n}×0.2{/n}，{h}弱点{/h}面积 {n}×3{/n}",
		"terms": [&"clock", &"panic", &"dual_resonance"],
	},
	"dual_hysterical_rampage": {
		"line": "打爆{h}弱点{/h}以 {n}×3.5{/n} 轰向墙体，{h}撞墙{/h}瞬间连锁引爆全场弱点",
		"terms": [&"panic", &"wall_slam", &"dual_resonance"],
	},
	"dual_slumber_magma": {
		"line": "出手 {n}×0.8{/n}；{h}时钟{/h}爆炸轰飞带钟敌（{n}×3.0{/n}），实际{h}撞墙{/h}处升起 {n}4m / 45{/n} 伤地刺",
		"terms": [&"clock", &"wall_slam", &"dual_resonance"],
	},
	"dual_spiteful_deluge": {
		"line": "暴怒×悲伤双重共鸣（原水债反击与击碎泪晶机制已在悲伤重做中停用）",
		"terms": [&"wall_slam", &"tear_crystal", &"dual_resonance"],
	},
	"dual_suffocating_mire": {
		"line": "泥沼内敌攻速 {n}×0.5{/n}、敌弹仅剩 {n}5%{/n} 速，沼内触发死亡{h}泪晶{/h}掉落时数量 {n}×2{/n}",
		"terms": [&"time_field", &"tear_crystal", &"dual_resonance"],
	},
	"dual_tearful_panic": {
		"line": "打碎实体{h}弱点{/h}砸出 {n}5m / 2s{/n} 深潭聚敌（吸力 {n}12{/n}）并灌满 {n}5{/n} 层{h}溶蚀{/h}",
		"terms": [&"panic", &"splash", &"dual_resonance"],
	},
}

## Concise 1-line headlines & mechanic tags for all 30 WeaponHammerCatalog specs.
const HAMMER_COPY: Dictionary = {
	# Obsidian Pistol
	"pistol_finale_six": {"line": "弹匣{h}清空末发{/h}必暴击、穿透 {n}2{/n} 敌并分裂 {n}3{/n} 枚回响弹（含右键扇射）", "terms": [&"hammer_reforge"]},
	"pistol_wild_fan": {"line": "右键改为 {n}0.03s{/n} 瞬倾余弹且移除 {n}0.85×{/n} 衰减，贴脸爆发霰射", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"pistol_rail_hammer": {"line": "右键改为 {n}0.65s{/n} 蓄力磁轨（耗 {n}3{/n} 弹、{n}3.4×{/n} 伤）穿透并直碎晶盾", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"pistol_deflect_reload": {"line": "换弹前 {n}0.35s{/n} 展开弹反弧光，成功弹反立即满弹且下发 {n}+80%{/n} 伤", "terms": [&"hammer_reforge"]},
	"pistol_ricochet_trick": {"line": "命中敌或墙体向 {n}12m{/n} 内折射 {n}1{/n} 次（{n}85%{/n} 伤，可叠暴怒跳弹）", "terms": [&"hammer_reforge", &"wall_slam"]},
	"pistol_exec_refund": {"line": "弱点或暴击击杀立即直补 {n}2{/n} 弹并重置射击间隔", "terms": [&"hammer_reforge", &"panic"]},
	# Rifle
	"rifle_resonant_burst": {"line": "改写为 {n}0.09s{/n} 无后坐三连点射，第 {n}3{/n} 发必触高倍率弱点穿刺", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"rifle_sniper_core": {"line": "右键开镜切 {n}0.28s{/n} 射手模式（耗 {n}2{/n} 弹、{n}2.8×{/n} 穿透），腰射全自动", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"rifle_zero_suppression": {"line": "连中同目标 {n}5{/n} 发后免耗弹匣，射速逐发飙升至 {n}1.45×{/n}", "terms": [&"hammer_reforge"]},
	"rifle_dash_recharge": {"line": "每次冲刺回复 {n}40%{/n} 弹匣，冲刺后 {n}1.2s{/n} 前 {n}6{/n} 发零散布微追踪", "terms": [&"hammer_reforge"]},
	"rifle_crystal_grenade": {"line": "每第 {n}8{/n} 发附带微型晶簇榴弹（{n}3.5m{/n} 范围爆炸与强硬直）", "terms": [&"hammer_reforge"]},
	"rifle_shatter_overpen": {"line": "开镜击穿首目标后，身后扇形迸射 {n}3{/n} 枚 {n}45%{/n} 伤碎晶弹片", "terms": [&"hammer_reforge"]},
	# Shotgun
	"shotgun_rail_slug": {"line": "{n}8{/n} 弹片合一为穿甲独头弹（{n}1.35×{/n} 总伤、射程翻倍、穿透 {n}2{/n} 敌）", "terms": [&"hammer_reforge", &"hammer_exclusive", &"wall_slam"]},
	"shotgun_wide_fan": {"line": "弹片增至 {n}14{/n} 枚并改写为 {n}16°×2°{/n} 水平宽幕，横扫整排触发赐福", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"shotgun_double_barrel": {"line": "右键改为双发齐射（耗 {n}2{/n} 发、{n}16{/n} 弹片），贴脸瞬破晶盾", "terms": [&"hammer_reforge"]},
	"shotgun_recoil_leap": {"line": "空中开火强反冲滞空；空中或冲刺后 {n}1s{/n} 免耗弹且增伤 {n}+35%{/n}", "terms": [&"hammer_reforge"]},
	"shotgun_blade_synergy": {"line": "短刃命中或弹反立即装填 {n}3{/n} 发霰弹，下枪附带 {n}+100%{/n} 破盾", "terms": [&"hammer_reforge"]},
	"shotgun_delayed_detonate": {"line": "弹片嵌入 {n}0.6s{/n} 后二次炸裂（每片 {n}+35%{/n}），嵌 ≥{n}6{/n} 片触大硬直", "terms": [&"hammer_reforge"]},
	# Gatling
	"gatling_maglev_spin": {"line": "移除 {n}0.55s{/n} 预热（按下即满速），开火移速解放至 {n}0.95×{/n}", "terms": [&"hammer_reforge"]},
	"gatling_critical_melt": {"line": "热量 ≥{n}75%{/n} 不再锁死，转为 {n}12m{/n} 锥形穿透熔流（伤害 {n}×1.4{/n}）", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"gatling_vent_blast": {"line": "右键清空过热槽并轰出高爆冲击弹（最高 {n}280{/n} 伤与强击退）", "terms": [&"hammer_reforge", &"hammer_exclusive", &"wall_slam"]},
	"gatling_casing_mines": {"line": "每射 {n}10{/n} 发抛洒 {n}1{/n} 枚晶壳地雷（触敌引爆 {n}55{/n} 范围伤）", "terms": [&"hammer_reforge"]},
	"gatling_twin_ap": {"line": "射速 {n}0.55×{/n}，双管同步射出穿甲弹（{n}2.2×{/n} 伤、贯穿、散布减半）", "terms": [&"hammer_reforge"]},
	"gatling_vamp_cool": {"line": "每次击杀立刻削减 {n}35%{/n} 过热并直补 {n}15{/n} 发弹药", "terms": [&"hammer_reforge"]},
	# Laser
	"laser_tri_prism": {"line": "主光束命中向 {n}10m{/n} 内至多 {n}2{/n} 敌折射分叉（各 {n}55%{/n} 伤并触发赐福）", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"laser_pulse_cannon": {"line": "改为长按 {n}0.8s{/n} 充能释放贯穿全场超宽巨束（满档 {n}2.2×{/n} 爆发）", "terms": [&"hammer_reforge", &"hammer_exclusive"]},
	"laser_heat_lock": {"line": "增温压缩至 {n}1.1s{/n}，停火后 {n}2.2s{/n} 内锁定当前增温档位不回落", "terms": [&"hammer_reforge"]},
	"laser_scorch_trail": {"line": "光束留存 {n}3.0s{/n} 高温灼痕，踏入敌人受 {n}45%{/n} DPS 并减速 {n}25%{/n}", "terms": [&"hammer_reforge"]},
	"laser_mirror_bounce": {"line": "光束命中墙体或石柱镜像反射 {n}1{/n} 次，反射段伤害 {n}+45%{/n}", "terms": [&"hammer_reforge"]},
	"laser_critical_implode": {"line": "满档（≥{n}1.8×{/n}）持续照射 {n}0.8s{/n} 触发 {n}4m / 140{/n} 真伤内爆并清 {n}30%{/n} 热", "terms": [&"hammer_reforge"]},
}


## Code-verified detail overrides where raw .tres descriptions omit runtime conditions.
## Keeps BoonData.description untouched for external callers while showing exact rules in the drawer.
const BOON_DETAIL_OVERRIDES: Dictionary = {
	"sloth_dash_ripple": "冲刺时在起点与落点各留一圈 2.5 米光环，踩入敌人定身 1 秒并挂上时钟。\n冲刺落地后需站定 0.5 秒，下一枪或下一刀伤害才提升 +50%。",
	"fear_paranoia": "发慌的敌人开火时，有 35% 概率使该发敌弹对玩家无伤，并自动转向视野内（无遮挡）最近的一名存活同伴。",
	"sorrow_dash_ribbon": "冲刺落地时在落点炸开 5.2 米水波，按固定基数 40×30% = 12 伤结算，不直接叠加溶蚀。",
	"sorrow_echo": "每拾取一颗泪晶，在脚下炸开 4 米水波，按固定基数 40×20% = 8 伤结算。",
	"dual_slumber_magma": "你的出手速度 ×0.8。\n时钟爆炸时，全场带钟敌人以 3.0× 击退力轰向墙体；仅在实际撞墙处升起半径 4 米、45 伤地刺。",
	"dual_tearful_panic": "打碎实体弱点面时砸出半径 5 米、持续 2 秒的深潭（普通部位暴击不触发）。\n深潭以 12 吸力聚拢周围敌人并灌满 5 层溶蚀。",
	"dual_suffocating_mire": "泥沼内的敌人攻速 ×0.5，敌弹速度仅剩 5%。\n敌人在泥沼内触发死亡泪晶掉落时，掉落数量翻倍（不凭空为零溶蚀敌人生成泪晶）。",
	"dual_spiteful_deluge": "当前版本中水债延迟扣血与挥刃击碎泪晶事件均已停用，仅保留双重共鸣挂钩（无主动触发）。",
}


static func highlight_hex_for_boon(data: BoonData) -> String:
	if data == null:
		return HL_DUAL
	if data.rarity == BoonData.Rarity.DUAL:
		return HL_DUAL
	match data.sin:
		BoonData.Sin.SLOTH:
			return HL_SLOTH
		BoonData.Sin.FEAR:
			return HL_FEAR
		BoonData.Sin.WRATH:
			return HL_WRATH
		BoonData.Sin.SORROW:
			return HL_SORROW
		BoonData.Sin.PRIDE:
			return HL_PRIDE
		_:
			return HL_DUAL


static func _render_template(template: String, accent_hex: String) -> String:
	var out := template
	out = out.replace("{h}", "[b][color=#%s]" % accent_hex)
	out = out.replace("{/h}", "[/color][/b]")
	out = out.replace("{n}", "[b][color=#%s]" % HL_NUM)
	out = out.replace("{/n}", "[/color][/b]")
	return out


static func _auto_highlight_fallback(raw_text: String, accent_hex: String) -> String:
	var cleaned := raw_text.strip_edges()
	if cleaned.is_empty():
		return ""
	var first_line := cleaned.split("\n", false)[0].strip_edges()
	var rx := RegEx.new()
	rx.compile("([+\\-−×≥≤]?\\d+(?:\\.\\d+)?(?:%|s|m|米|秒|层|发|枚|×)?)")
	return rx.sub(first_line, "[b][color=#%s]$1[/color][/b]" % accent_hex, true)


static func _term_entry(term_id: StringName) -> Dictionary:
	if TERMS.has(term_id):
		return (TERMS[term_id] as Dictionary).duplicate(true)
	return {}


static func _fallback_terms_for_boon(data: BoonData) -> Array[StringName]:
	var out: Array[StringName] = []
	if data == null:
		return out
	if data.slot == BoonData.Slot.PULSE:
		out.append(&"pulse_slot")
	if data.rarity == BoonData.Rarity.DUAL:
		out.append(&"dual_resonance")
	match data.sin:
		BoonData.Sin.SLOTH:
			out.append(&"clock")
		BoonData.Sin.FEAR:
			out.append(&"panic")
		BoonData.Sin.WRATH:
			out.append(&"wall_slam")
		BoonData.Sin.SORROW:
			out.append(&"splash")
		BoonData.Sin.PRIDE:
			out.append(&"pride_edict")
		BoonData.Sin.RIFT:
			out.append(&"rift_curse")
	return out.slice(0, 3)


static func boon_headline_bbcode(data: BoonData) -> String:
	if data == null:
		return ""
	var hex := highlight_hex_for_boon(data)
	if BOON_COPY.has(data.id):
		return _render_template(String(BOON_COPY[data.id]["line"]), hex)
	return _auto_highlight_fallback(data.description, hex)


static func boon_term_ids(data: BoonData) -> Array[StringName]:
	if data == null:
		return []
	if BOON_COPY.has(data.id):
		var raw: Array = BOON_COPY[data.id]["terms"]
		var typed: Array[StringName] = []
		for item in raw:
			typed.append(StringName(item))
		return typed.slice(0, 3)
	return _fallback_terms_for_boon(data)


static func build_boon_payload(data: BoonData, replaced: BoonData = null) -> Dictionary:
	if data == null:
		return {}
	var accent := BoonPresentation.crystal_accent(data)
	var rim := BoonPresentation.crystal_rim(data)
	var terms: Array[Dictionary] = []
	for tid in boon_term_ids(data):
		var entry := _term_entry(tid)
		if not entry.is_empty():
			terms.append(entry)
	var callout_title := ""
	var callout_body := ""
	var callout_accent := Color.TRANSPARENT
	if replaced != null:
		callout_title = "核心槽位替换"
		callout_accent = CrystalStyle.WARNING_CRIMSON
		var old_line := boon_headline_bbcode(replaced)
		var new_line := boon_headline_bbcode(data)
		callout_body = "[color=#ebb2b4]卸下：[/color][b]%s[/b] — %s\n[color=#%s]换上：[/color][b]%s[/b] — %s" % [
			replaced.name,
			old_line,
			highlight_hex_for_boon(data),
			data.name,
			new_line,
		]
	var meta := "%s · %s" % [BoonPresentation.identity(data), BoonPresentation.SLOT_NAMES[data.slot]]
	var detail_text := String(BOON_DETAIL_OVERRIDES.get(data.id, data.description.strip_edges()))
	var show_detail := replaced == null and not detail_text.is_empty()
	return {
		"key": "boon:" + data.id,
		"eyebrow": "MECHANICS // 机制词条",
		"title": data.name,
		"subtitle": meta,
		"accent": accent,
		"rim": rim,
		"callout_title": callout_title,
		"callout_body": callout_body,
		"callout_accent": callout_accent,
		"detail_title": "完整效果" if show_detail else "",
		"detail_body": detail_text if show_detail else "",
		"terms": terms,
	}


static func rift_headline_bbcode(offer: Dictionary) -> String:
	var c_id := String(offer.get("curse_id", ""))
	var b_id := String(offer.get("blessing_id", ""))
	var rooms := maxi(1, int(offer.get("rooms_left", 2)))
	var tier := int(offer.get("tier", RiftManager.TIER_COMMON))
	var c_spec := RiftManager.curse_spec(c_id)
	var c_desc := String(c_spec.get("description", c_id))
	var b_desc := RiftManager.format_blessing_description(b_id, tier)
	return "承受 [b][color=#%s]%d 场 · %s[/color][/b]  →  蜕变 [b][color=#%s]%s[/color][/b]" % [
		HL_CURSE,
		rooms,
		c_desc,
		HL_BLESSING,
		b_desc,
	]


static func build_rift_payload(offer: Dictionary) -> Dictionary:
	var c_id := String(offer.get("curse_id", ""))
	var b_id := String(offer.get("blessing_id", ""))
	var rooms := maxi(1, int(offer.get("rooms_left", 2)))
	var tier := int(offer.get("tier", RiftManager.TIER_COMMON))
	var c_spec := RiftManager.curse_spec(c_id)
	var b_spec := RiftManager.blessing_spec(b_id)
	var tier_txt := RiftManager.tier_name(tier)
	var raw_tier_col := RiftManager.tier_color(tier)
	var accent := raw_tier_col.lerp(CrystalStyle.RIFT_CORE, 0.32)
	var rim := raw_tier_col.lerp(CrystalStyle.TEXT_PRIMARY, 0.28)

	var term_ids: Array[StringName] = [&"rift_curse", &"rift_blessing"]
	if c_id == "stagnant_pulse" or b_id == "runaway_pulse":
		term_ids.append(&"pulse_slot")
	var terms: Array[Dictionary] = []
	for tid in term_ids:
		var entry := _term_entry(tid)
		if not entry.is_empty():
			terms.append(entry)

	var c_name := String(c_spec.get("name", c_id))
	var c_desc := String(c_spec.get("description", ""))
	var b_name := String(b_spec.get("name", b_id))
	var b_desc := RiftManager.format_blessing_description(b_id, tier)

	var breakdown := "[color=#e69ea4][b]代价（%d 场）[/b][/color] %s：%s\n[color=#d4c096][b]蜕变（%s）[/b][/color] %s：%s" % [
		rooms,
		c_name,
		c_desc,
		tier_txt,
		b_name,
		b_desc,
	]

	return {
		"key": "rift:%s:%s:%d:%d" % [c_id, b_id, rooms, tier],
		"eyebrow": "RIFT CONTRACT // 契约拆解",
		"title": "%s → %s" % [c_name, b_name],
		"subtitle": "裂隙契约 · %s · 倒计时 %d 场" % [tier_txt, rooms],
		"accent": accent,
		"rim": rim,
		"callout_title": "代价与蜕变",
		"callout_body": breakdown,
		"callout_accent": CrystalStyle.WARNING_CRIMSON,
		"detail_title": "",
		"detail_body": "",
		"terms": terms,
	}


static func hammer_headline_bbcode(spec: WeaponHammerCatalog.HammerSpec) -> String:
	if spec == null:
		return ""
	if HAMMER_COPY.has(spec.id):
		return _render_template(String(HAMMER_COPY[spec.id]["line"]), HL_HAMMER)
	return _auto_highlight_fallback(spec.description, HL_HAMMER)


static func build_hammer_payload(spec: WeaponHammerCatalog.HammerSpec) -> Dictionary:
	if spec == null:
		return {}
	var partner_id := WeaponHammerCatalog.exclusive_partner(spec.id)
	var partner := WeaponHammerCatalog.get_spec(partner_id) if not partner_id.is_empty() else null
	var has_excl := partner != null

	var term_ids: Array[StringName] = []
	if HAMMER_COPY.has(spec.id):
		for item in HAMMER_COPY[spec.id]["terms"]:
			term_ids.append(StringName(item))
	else:
		term_ids.append(&"hammer_reforge")
		if has_excl:
			term_ids.append(&"hammer_exclusive")
	var terms: Array[Dictionary] = []
	for tid in term_ids.slice(0, 3):
		var entry := _term_entry(tid)
		if not entry.is_empty():
			terms.append(entry)

	var callout_title := "互斥锁定" if has_excl else "兼容性"
	var callout_accent := CrystalStyle.WARNING_CRIMSON if has_excl else CrystalStyle.POSITIVE_SAGE
	var callout_body := ""
	if has_excl:
		callout_body = "与 [b][color=#e69ea4]「%s %s」[/color][/b] 不可共存（%s）" % [
			partner.slot_code,
			partner.display_name,
			partner.badge,
		]
	else:
		callout_body = "自由混搭 · 可与当前武器任意其他重铸锤共存（上限 2 枚）。"

	var w_spec := WeaponCatalog.get_spec(spec.weapon_id)
	var w_name := w_spec.display_name if w_spec != null else spec.weapon_id
	var detail_text := spec.description
	if spec.id == "pistol_finale_six":
		detail_text = "清空弹匣的最后一发（随满匣升级同步）必暴击、穿透 2 名敌人并分裂 3 枚扇形回响弹，右键扇射耗空同样触发。"
	return {
		"key": "hammer:" + spec.id,
		"eyebrow": "REFORGE SPEC // 重铸细则",
		"title": "%s · %s" % [spec.slot_code, spec.display_name],
		"subtitle": "%s · %s" % [w_name, spec.badge],
		"accent": CrystalStyle.MUTED_BRONZE,
		"rim": CrystalStyle.MUTED_BRONZE_LIGHT,
		"callout_title": callout_title,
		"callout_body": callout_body,
		"callout_accent": callout_accent,
		"detail_title": "完整改造效果",
		"detail_body": detail_text,
		"terms": terms,
	}
