class_name GamePalette
extends RefCounted

## Core palette used by the game and its UI, plus the bright-red missile alert.
const BLACK := Color(0.0, 0.0, 0.0, 1.0)
const WHITE := Color(1.0, 1.0, 1.0, 1.0)

## 50% grey: #808080. Used for static 1 km dust dots and the afterburner trail.
const GRAY_50 := Color(0.5019607843, 0.5019607843, 0.5019607843, 1.0)

## Dark red: #8B0000. Use for the 4 km boundary-proximity hatch bands.
const DARK_RED := Color(0.5450980392, 0.0, 0.0, 1.0)
## Bright red: #FF0000. Reserved for the incoming active-radar missile warning
## wedge around the aircraft; all other red elements stay DARK_RED.
const BRIGHT_RED := Color(1.0, 0.0, 0.0, 1.0)
