# Sorrow S3 Elegy Cloister & Anti-Plastic VFX Overhaul

Production acceptance proof for the flagship visual upgrade (`S3 + G-A + B-A + E-A`), rendered on Windows Godot 4.7.2 Forward+ AgX (RTX 4060, 1920×1080).

## Flagship Default Presets Locked

| Track | Module | Locked Default | Key Upgrades |
| --- | --- | --- | --- |
| **Sorrow Architecture & Lighting** | `MonumentOptics` / `environments/sorrow/` | **S3** (`Rain-Worn Elegy Cloister`) | Full geometry UV & winding fix, 5-step POM wet stone & tidal wetness shader, unified AgX + `ReflectionProbe` + 128-step SSR across court/archive/boss |
| **Gunplay & Ballistics VFX** | `WeaponVFXStyle` / `weapons/effects/` | **G-A** (`OBSIDIAN_PRISM`) | Anti-plastic HDR ballistic tracers, directional muzzle flash, high-heat laser core, weakpoint crystal impacts, melee slash trail & scorch |
| **Boon & Sorrow Ripple VFX** | `BoonVfxStyle` / `buffs/effects/` | **B-A** (`PHYSICAL_FLUID`) | Voronoi caustic screen-space refraction ripples, 3D breaking wave crests, `BoonVfxStyle.surface_y()` opaque-water elevation fix, faceted crystal projectiles & stasis domes |
| **Enemy & Boss VFX** | `EnemyVfxStyle` / `actors/enemy/` / `actors/boss/` | **E-A** (`TACTICAL_OBSIDIAN`) | Dark PBR projectiles with 0.1s HDR threat cores, volumetric `SorrowCry` & `WrathShockwave`, Monolith vortex tells, 4-realm differentiated death shatters |

## Curated 1920×1080 Acceptance Screenshots

- `hero_01_sorrow_S3_GA_BA_EA_combat.png` — S3 Elegy Cloister FPV combat with G-A rifle fire/crit, B-A Voronoi caustic dash ripple & water blades on `water_mirror`, E-A threats/shatter, and live HUD
- `hero_03_sorrow_S3_boss_spectacle.png` — S3 Whale Basin boss arena (`SorrowMonolith`) with stained-glass gold dome reflections, vortex/slap tells, B-A pulse surge & water blades, and G-A gatling fire
- `07_S3_court.png` — S3 Rain-Worn Elegy Cloister architectural & lighting baseline
- `02_sorrow_dash_ba.png` — B-A Sorrow dash refractive Voronoi caustic ripple & 3D breaking wave crest close-up
