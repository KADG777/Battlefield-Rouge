class_name CollisionLayers
## Physics layer bits, in one place. Bullets test WORLD | HITBOXES only, so
## an actor's movement capsule never stops a bullet before its hitboxes.

## Nothing at all. Use it where a body should not scan or be scanned, instead
## of writing a bare 0 that reads like a mistyped layer.
const NONE := 0
## Level geometry and props. Layer 1.
const WORLD := 1 << 0
## The player's movement capsule. Layer 2.
const ACTORS := 1 << 1
## Enemy movement capsules. Layer 3. Not in an enemy's own mask, so soldiers
## pass through each other instead of squeezing a body into a map corner.
const ENEMIES := 1 << 2
## Hitbox bodies that take damage. Layer 4.
const HITBOXES := 1 << 3
## Invisible walls above the map rim, which only the player moves into: a
## pitched dash can lift it over the 4 m boundary. They are not WORLD, so
## bullets pass through instead of stopping short of the map edge. Layer 5.
const BOUNDARY := 1 << 4

## Blade interception volume, only projectile sweeps query this area. Layer 6.
const PARRY := 1 << 5
## The edge of Wrath's boss arena. Only the Wrath Spire scans it. Layer 7.
const WRATH_BOSS_BOUNDARY := 1 << 6
## Hitboxes on player-team decoys (FearDecoy). Enemy bullets and beams scan it
## so they still hit and destroy the decoy, while player weapons/abilities scan
## HITBOXES only and shoot straight through without stopping. Layer 8.
const DECOY_HITBOXES := 1 << 7
## Unwalkable terrain edges that only opted-in enemy capsules and blinks scan. Layer 9.
const ENEMY_TERRAIN_BOUNDARY := 1 << 8
