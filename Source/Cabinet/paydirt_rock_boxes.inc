# Fitted to the visible cabinet GLB, including its control shelf and lever.
# Both representations share centre and half extents, in metres.
.macro cabinet_box cx, cy, cz, hx, hy, hz
    .float \cx, \cy, \cz, \hx, \hy, \hz
.ifdef paydirt_precise_geometry
    .float 0, 0, 0, 1  # Identity rotation in the accurate-shape table.
.endif
    .byte 0, 0, 0, 0
.endm
# Base plinth
    cabinet_box 0.00000, 0.04300, 0.01200, 0.38000, 0.04300, 0.27500
# Cabinet lower body
    cabinet_box 0.00000, 0.46300, 0.02500, 0.38200, 0.37700, 0.27300
# Control shelf
    cabinet_box 0.00000, 0.93800, 0.06850, 0.37600, 0.09800, 0.31250
# Reel housing
    cabinet_box 0.00000, 1.18600, 0.02600, 0.37200, 0.15000, 0.27000
# Marquee
    cabinet_box 0.00000, 1.50300, -0.02300, 0.37200, 0.16700, 0.23000
# Lever mounting boss
    cabinet_box 0.38150, 1.03300, 0.03400, 0.02250, 0.05700, 0.05400
# Lever
    cabinet_box 0.43600, 1.16200, 0.06000, 0.04200, 0.13700, 0.03800
.purgem cabinet_box
