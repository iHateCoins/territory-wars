# G5.2 surface wear

Set `degradation` in a geography profile. Downtown Spokane uses 0.72.
Omitting the key gives 0.55. Zero restores G5.1 surfaces and 1 gives the
strongest wear. Call `city.apply_weathering(0.0)` on a ready downtown
scene to compare in place. Runtime changes last for that scene only.

The profile seed shifts a shared pattern sampled in projected map metres.
Each building also varies by footprint index. Changing the order of imported
footprints can change individual facades. Opaque and faded buildings use
the same shader logic. No Spokane landmarks or extra OSM tags are required.

Wear affects shading only. It adds fragment work on covered pixels without
spawning props, changing collision or rerolling vegetation. For performance
checks compare frame times at zero and the profile setting with a fixed
camera. The headless test checks material settings and scene state only.

Run `godot --headless -s tests/g5_weathering.gd --quit-after 120` from the project root.
