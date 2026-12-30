# G9.3 street art

Set the geography profile's `street_ink` to zero to disable the layer.
Spokane uses 0.72 and other profiles default to 0.65. Density adjusts the
chance of a poster on a blank service bay and the target number of ground
markings per block. Narrow blocks may have no suitable location.

One mesh contains all cutout quads. UV.x selects a row of street_ink.svg.
For the first four rows UV.y is the block index. For the last two it is
the building index used by the occlusion mask. UV2 carries local coordinates.
The atlas uses outlined Caveat Bold, Barlow Condensed Bold and DejaVu Sans Bold.

The crown tag uses the current syndicate color. Neutral blocks hide it.
The radar's ownership-change check refreshes the lookup texture, including
after loading a campaign. Tags never determine ownership or affect gameplay.

The other ground rows are anti-Novapic graffiti, Old Net slogans and one
possible Paul rumor. The planner checks a centered 32 m sightline before
placing the rumor. It is graffiti, not confirmation of Paul's status.
The two paper rows are torn recruitment posters and a fictional 2029 ad.
They hide when the host building starts fading.

After import run `godot --headless -s tests/g9_street_ink.gd --quit-after 60`.
