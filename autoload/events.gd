extends Node
## Global signal bus. Actors and components only emit here; they never read
## or write run state. See ARCHITECTURE.md.

signal enemy_killed(enemy: Node)
signal enemy_registered(enemy: Node3D)
signal projectile_registered(projectile: Node3D)
## Any gun fired, so enemies can hear it.
signal gunshot(position: Vector3)
## A blade landed on a capture point. Enemies hear it like a gunshot.
signal clock_struck(position: Vector3)
signal player_died
## The zone has no enemies left; its capture point opens.
signal zone_cleared(zone_index: int)
signal point_captured(zone_index: int)
signal buff_chosen(buff: Resource)
signal boon_chosen(boon: Resource)
signal run_won

## Presentation hook: count of defeated inner demons (0..4).
signal sin_defeated(count: int)
## Successful blade reflection; UI owns the optional hitstop.
signal blade_parried(position: Vector3)
## Off-screen ambush / flank telegraph; HUD renders a directional warning arc.
signal ambush_warning(source: Node3D, world_position: Vector3, duration: float, color: Color)
signal ambush_warning_cleared(source: Node3D)
