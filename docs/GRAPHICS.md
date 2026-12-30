# Hostile Acquisition graphics handoff

**Baseline through G8.2 · December 30, 2026**

Loren playtested the graphics before G8.2 and reported that they worked well. G8.2 adds impact effects and still needs an in-game visual and frame-time check. The next development focus is balancing and gameplay features. Start new work from the latest `testing` branch and push there. The G8.2 promotion to `main` was requested separately.

## Implemented

| Pass | What the player sees | Where to start |
| --- | --- | --- |
| Title | Hostile Acquisition wordmark, city background and Novapic sponsorship | `spokane/title/presentation.gd` |
| G1 | Directional shadows, ambient lighting, contrast and renderer-specific effects | `spokane/streetscape.gd` |
| G2 | Textured asphalt, road wear, sidewalks, curbs, drains and crossings | `spokane/pavement.gd` |
| G3–G3.1 | Varied masonry, window bays, entrances and rooftop equipment with building fade | `spokane/facades.gd`, `spokane/architecture.gdshaderinc` |
| G4 | Street furniture, signal posts, roof ducts and relays | `spokane/furniture.gd`, `spokane/streetscape.gd` |
| G5.1 | Trees, shrubs, grass and tagged green space | [Vegetation](../spokane/VEGETATION.md) |
| G5.2 | Seeded surface deterioration, runoff, rust and pavement cracks | [Weathering](../spokane/WEATHERING.md) |
| G5.3 | Wrecks, broken masonry, barriers and loose debris, all decorative | [Abandoned sites](../spokane/REMNANTS.md) |
| G6 | Sedan, Van, Luxury and Armored models with animated wheels and brake lights | `spokane/motorworks.gd`, `spokane/vehicle.gd` |
| G7 | Skinned people, clothing variants, gait, aiming and existing ragdoll support | `spokane/human.gd`, `spokane/tailor.gd`, `spokane/impact.gd` |
| G8.1 | Directional muzzle flash, brief illumination, smoke, brass, tracers and recoil | [Gunfire](../spokane/GUNFIRE.md) |
| G8.2 | Surface-specific impacts, temporary bullet marks, blood mist and directional spatters | `spokane/bullet_impacts.gd`, `spokane/hit_surfaces.gd` |
| G9.1–G9.2 | Novapic, Digital Cowboy and NeoNovaNet advertising and five government notices | [Advertising](../spokane/ADVERTISING.md) |
| G9.3 | Ownership-colored tags, deteriorated posters and one possible Paul rumor per map | [Street art](../spokane/STREET_INK.md) |

## Notes for balancing and gameplay work

- Keep map generation portable. Spokane is the current profile in `spokane/geography.gd`. Use projected OSM geometry and the profile seed for new scenery. Other cities still need their own imported map data.
- The billboard mix, vegetation, weathering, abandoned sites and street art have independent profile settings. Keep visual randomness separate from campaign randomness.
- `war.gd` owns projectile sweeps, hit selection, damage and cooldowns. Weapon accuracy remains deferred. G8.1 and G8.2 leave those rules in place. Sparks cannot deal damage, bullets do not bounce and windows keep their collision.
- G8.2 looks up ground-floor bays on the existing collision shell. It distinguishes concrete, brick, glass and shutters, and checks the car mesh after a vehicle hit. Vehicle marks move with the body and building marks hide during occlusion. Horizontal rounds do not strike the road directly. Falling fragments can kick up asphalt grit.
- Effects pause with the combat clock. Each impact layer allows 240 moving fragments, 20 puffs and 192 surface marks. Marks last up to 35 simulation seconds, can be recycled earlier and are not saved. The 120 m cutoff affects visuals only. `war.impacts.blood_enabled` controls new blood effects in code.
- A new syndicate color or ownership rule should also be checked against the radar and street tags. Neutral territory has no tag. The rare graffiti is an in-world rumor about Paul, who remains dormant in the lore.

## Remaining roadmap

| Pass | Remaining work |
| --- | --- |
| G8.3 | Directional hit reactions, smoother ragdoll transitions, pedestrian impacts, blood pooling and wound trails. Basic ragdolls already exist. |
| G8.4 | Tire smoke, skid marks, collision debris, damaged lights and bodywork, and engine smoke. Permanent destruction and explosions still need a gameplay decision. |
| G8.5 | Coordinate cleanup, lifetimes and density across casings, impact marks, debris, blood and smoke. Check sustained firefights and revisited blocks. |
| G10 | Profile the full city on target hardware. Measure frame times, draw calls, memory and scene startup before choosing further optimization or quality settings. |

## Verification

Import with `godot --headless --import` and run the graphics tests from the repository root. Check each log for its PASS line and any script errors. A timeout alone is inconclusive.

```bash
for test in tests/g*.gd; do
    godot --headless -s "$test" --quit-after 120
done
```

For G8.2, repeat `tests/g8_impacts.gd` with `--rendering-method forward_plus`, `mobile` and `gl_compatibility`. These checks exercise game state and geometry. They do not benchmark a GPU.

For live review, fire across a storefront with masonry, shutters and glass. Check a passing vehicle, walk behind a marked building, pause on the strategic map, then return after 35 seconds of simulation. Check close and far zoom, hit readability, mark placement and frame time during a busy firefight.
