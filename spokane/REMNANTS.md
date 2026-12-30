# G5.3 abandoned sites

Set the geography profile's `remnants` value before building the scene.
Zero disables the layer. The default is 0.5 and Spokane uses 0.65.
At 1 the generator tries one site per 42 m grid cell, skipping crowded
cells. Density changes the grid spacing and can move sites. The profile
seed and imported layout control their repeatable placement.

The planner uses projected block rings and the G5.1 clearance checks.
Supply roads, building footprints, holes and tagged areas to protect
them. Missing map features cannot be inferred. Only unclassified blocks
are candidates. The layout is independent of runtime weather changes.

Wrecks, masonry, barriers and rubble are scenery. They provide no
collision, cover, vehicle slots or salvage. They use eight shared meshes
in spatial batches and do not alter the saved campaign or navigation.

Run `godot --headless -s tests/g5_remnants.gd --quit-after 60` from the project root.
