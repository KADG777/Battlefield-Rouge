class_name WeaponData
extends Resource
## Tunable obsidian pistol data. The weapon has one magazine and one view.

enum FireMode { AUTO, SEMI }
enum SecondaryMode { ADS, FAN_HAMMER, NONE, SPIN_UP }

@export_category("Identity")
@export var weapon_id := "obsidian_pistol"
@export var display_name := ""
## First-person model. Null falls back to a placeholder box.
@export var view_scene: PackedScene
## HUD silhouette, rendered from the viewmodel by tools/render_icons.tscn.
@export var icon: Texture2D
## ProceduralAudio sound kind, e.g. "gun_pistol".
@export var gunshot_sound := "gun_pistol"

@export_category("Fire")
@export var fire_mode := FireMode.SEMI
@export var fire_interval := 0.18
## Damage one pellet does. The whole shot is `damage x pellets`.
@export var damage := 35.0
## Multiplier applied on weakpoint (head) hits, scaled by target headshot resistance.
@export var weakpoint_multiplier := 1.5
## Rays per shot; the pistol uses one.
@export var pellets := 1
@export var max_range := 180.0
@export var falloff_start := 30.0
@export var falloff_end := 90.0
@export var min_damage_scale := 0.5

@export_category("Spread (degrees)")
@export var hip_spread := 2.0
@export var ads_spread := 0.35
@export var spread_per_shot := 0.5
@export var spread_recovery := 7.0
@export var max_spread := 6.0
@export var move_spread_scale := 1.5
@export var airborne_spread_scale := 2.5

@export_category("Recoil")
## Vertical kick per shot, in degrees.
@export var camera_kick := 1.2
@export var camera_yaw := 0.3
@export var camera_return_time := 0.12
## Fraction of the kick that stays until the player pulls the mouse down.
@export_range(0.0, 1.0) var recoil_manual := 0.0

@export_category("Feel")
## Presentation only. None of these move a bullet or change a gameplay number.
## Viewmodel kick per shot: metres pushed back along +Z (towards the eye)...
@export var view_kick_back := 0.04
## ...degrees the muzzle rises, and the random yaw / roll (+-) on top.
@export var view_kick_pitch := 1.5
@export var view_kick_yaw := 0.4
@export var view_kick_roll := 0.6
## The viewmodel spring. Damping ratio = damping / (2 * sqrt(stiffness)); under
## 1 it rings once or twice, which is what gives a heavy gun its weight.
@export var view_spring_stiffness := 260.0
@export var view_spring_damping := 20.0
## Independent rotational spring & two-stage delayed wrist-torque feel.
## Zero keeps legacy single-spring behavior.
@export var view_rot_stiffness := 0.0
@export var view_rot_damping := 0.0
@export var view_torque_delay := 0.0
## Peak rotational torque impulse (deg/s) fired after `view_torque_delay` (x=pitch, z=inward roll).
@export var view_torque_pitch_vel := 0.0
@export var view_torque_roll_vel := 0.0
## Extra rearward axial velocity punch (m/s) applied on frame 0 for snappy Z shove.
@export var view_z_vel_kick := 0.0
## Directional camera roll kick per shot (degrees, presentation only).
@export var camera_roll_kick := 0.0
## Camera shake per shot: peak degrees, FOV punch as a fraction of the current
## FOV, and how long it takes to die away (seconds).
@export var shake_degrees := 0.1
@export var shake_fov_punch := 0.01
@export var shake_duration := 0.12
## Both kick and shake are scaled by this while aiming.
@export_range(0.0, 1.0) var aim_feel_scale := 0.5
## Maximum visual tracers per shot.
@export var max_tracers := 1

@export_category("Ammo")
@export var magazine_size := 8
@export var reserve_ammo := -1
@export var reload_time_tactical := 0.85
@export var reload_time_empty := 0.85

@export_category("Handling")
@export var ads_fov := 58.0
@export var ads_move_scale := 0.55
@export var ads_position := Vector3(0.08, -0.12, -0.33)
@export var hip_position := Vector3(0.23, -0.19, -0.37)

@export_category("Secondary")
@export var secondary_mode := SecondaryMode.ADS

@export_category("Fan Hammer")
@export var fan_fire_interval := 0.08
@export var fan_spread_per_shot := 1.8
@export var fan_max_spread := 10.0
@export var fan_damage_scale := 0.85
@export var fan_camera_kick := 1.6

@export_category("Spin Up")
@export var spin_up_time := 0.0
@export var spin_down_time := 0.0
@export var spin_move_scale := 1.0
## Subtle low-slung bracing offset applied while secondary pre-spinning (metres).
@export var spin_brace_offset := Vector3.ZERO
## Spread multiplier interpolated by spin progress while secondary pre-spinning.
@export_range(0.1, 1.0) var spin_brace_spread_scale := 1.0
## Subtle FOV delta (degrees, typically negative) while secondary pre-spinning.
@export var spin_brace_fov_delta := 0.0
@export var overheat_per_shot := 0.0
@export var overheat_cool_rate := 0.0
@export var overheat_cooldown_time := 0.0

@export_category("Beam")
@export var is_beam := false
@export var beam_dps := 0.0
@export var beam_heat_rate := 0.0
@export var beam_cool_rate := 0.0
@export var beam_max_damage_scale := 1.0
@export var beam_ramp_time := 0.0
@export var beam_tick_interval := 0.1
@export var beam_overheat_dwell := 0.0
@export var beam_overheat_cooldown_time := 0.0
@export var beam_high_heat_shake_degrees := 0.0
@export var beam_high_heat_sway_degrees := 0.0
