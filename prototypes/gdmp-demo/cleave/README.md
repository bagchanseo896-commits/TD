<!-- PROTOTYPE - NOT FOR PRODUCTION -->
# Cleave Test (prototype)

**Hypothesis:** drawing a line in the air with a webcam-tracked OK sign, while time is slowed, feels like a strong, readable spell.

## Controls
- Both palms open: shield
- One palm open: time slows right down (aim)
- OK sign (thumb and index touching), while slowed: the pinch is a brush and draws a line
- Let the pinch go: everything the line crossed is cut along it
- Keyboard test: Space = one palm, left mouse drag = draw, B = shield, R = reset

## Run
Main menu > Vision Tasks > Cleave Test, or `godot --path prototypes/gdmp-demo res://cleave/CleaveTest.tscn`
(`++ --keyboard` for mouse only, `++ --autoplay` for a scripted headless check).

## Credit
The cut (a sheet through the eye and both ends of the stroke) and its timing numbers follow "the Cleave" in
Small Magic v2.2.1 by Patch, MIT licence (`LICENSE-small-magic-MIT.txt`). Hand-shape detection is our own
(later Small Magic versions are not MIT and were not used).

## Status
in-progress

## Findings
(to fill in after playtests)