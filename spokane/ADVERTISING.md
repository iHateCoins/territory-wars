# G9.1 rooftop advertising

The optional geography profile key `advertising` sets the chance that a
footprint is considered. Spokane uses 0.52, the default is 0.46 and 0
disables placements. The seed and footprint index select the candidate
and brand without consuming simulation or rooftop equipment randomness.

The planner checks the projected roof polygon and existing rooftop units.
It favors edges facing the fixed gameplay camera, rejects narrow or concave
cuts and spaces signs at least 30 metres apart. It needs no local landmarks.
Only the host footprint is checked for roof clearance, so stacked or
overlapping OSM footprints may still conceal a panel.

The signs use the existing detail mesh, static shadow caster and building
fade mask. UV.x is the footprint ID. Surface codes 15–17 select Novapic,
Digital Cowboy and NeoNovaNet in the shared 1024 × 768 SVG. Each row is a
4:1 design with vertical bleed for mipmaps. Lettering is outlined from
DejaVu Sans Bold and Barlow Condensed Bold Italic. No runtime fonts are needed.

After import run `godot --headless -s tests/g9_advertising.gd --quit-after 60`.

## G9.2 public notices

`notice_share` is the probability that a selected screen shows a Novapic
notice. Spokane uses 0.32, other maps default to 0.30. Set it to 0 for
the G9.1 commercial layout or 1 for notices only. Selection is stable for
each footprint and uses the billboard's private generator. The artwork
stays fixed during play. No new mounting locations or collision bodies
are added.

Codes 18–22 select rows of `notices.svg`, in order of notice number.
The symbols are a checkmark, eye, recruit, disconnected globe and lock.
The label type is DejaVu Sans Bold and the headlines are Barlow Condensed
Bold, both outlined. The small print is intended for close views.
