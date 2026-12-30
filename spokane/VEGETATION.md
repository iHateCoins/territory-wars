# Vegetation for projected city profiles

The generator accepts the existing map coordinates in metres, with map Y
corresponding to Godot Z. Project OSM geometries before passing them to
the game. The generator does not fetch maps, convert latitude and longitude,
or infer local climate.

The optional profile dictionary controls planting. For example, a wetter
city with mostly deciduous trees could use the following values.

```gdscript
"vegetation": {"density":1.25, "conifers":0.18, "dryness":0.12, "tint":"f1fff5"}
```

Density ranges from 0 (off) to 2 and defaults to 1. Conifers and dryness
are fractions in [0,1] with defaults of 0.33 and 0.35. Tint defaults to
white. The scenario seed controls placement independently of gameplay RNG.

## Optional areas

Provide an array under profile.data.areas. Each entry has an outer ring,
OSM tags and optionally interior rings. Split multipolygons into separate
outer rings with their corresponding holes. Open and closed rings work.

```gdscript
"areas": [
    {"poly":[[8,8],[88,8],[88,62],[8,62]],
     "tags":{"leisure":"park"},
     "holes":[[[20,20],[30,20],[30,27],[20,27]]]},
    {"poly":[[40,8],[43,8],[43,62],[40,62]],"tags":{"surface":"paved"}}
]
```

The same tags can be supplied on blocks. Parks, gardens, recreational
grounds, woods, forests, meadows, grassland and scrub receive ground cover
and different planting densities. Supply paved paths as polygons with
surface tags. Hard surfaces, parking, water, buildings, pitches, playgrounds
and holes take priority over planting. The ground mask is limited to
2048 pixels on its longest side and applied to the lot interior material.

Untagged blocks receive sparse vegetation where clearance allows. A missing
parking or path polygon may therefore result in plants on an unmarked lot.
Keep the existing roads and buildings arrays for clearance checks. All
vegetation is visual only. The road and sidewalk widths come from pavement.gd.

Run the placement and batching checks after importing the Godot project.

```sh
godot --headless -s tests/g5_vegetation.gd --quit-after 120
```
