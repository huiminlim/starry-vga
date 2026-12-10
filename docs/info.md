<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

![Animated preview of the starry night sky](starry.gif)

This project shows an animated night sky over a city skyline on a VGA monitor. The picture is 640 × 480 pixels at 60 frames per second.

The design has no frame buffer. For each pixel, the logic calculates the colour from the pixel position (`pix_x`, `pix_y`) and an 11-bit frame counter. Most animations take their state from the frame counter, so the design needs few registers and fits in one tile. The colour logic has one pipeline register stage, and the outputs are registered. The sync signals have the same delay of 2 clocks, so the picture does not move. The `hvsync_generator` module makes the VGA sync signals and the pixel position.

Each feature is a separate module. A colour mixer selects the colour of each pixel in this priority order:

1. **Blanking:** Outside the visible area, all colour outputs are 0.
2. **Skyline** (`starry_lhm_skyline`): 53 buildings, one for each week of the author's GitHub contributions in 2021. The height of each building comes from the total contributions in that week. Each floor of a building is one day of the week. Its windows glow in GitHub greens, and the brightness shows the contribution level of that day. A counter finds the week column of each pixel, so the design needs no divider.
3. **Club mascot** (`starry_lhm_mascot`): a 20 × 24 pixel logo, shown at 2 × size. The logo is mirror-symmetric, so the ROM holds only its left half. In each 256-frame cycle, it rises from behind the skyline. It overshoots a little, bobs up and down, makes its visor glint, and then sinks back down. A table of 8 places and start times makes the appearances look random.
4. **Shooting star** (`starry_lhm_meteor`): a white 6 × 6 pixel square. In each 128-frame cycle, it starts at x = 0, y = 240, and moves 5 pixels to the right and 1 pixel up at each frame. Its position comes from the frame counter.
5. **Fireworks** (`starry_lhm_fireworks`): two launchers fire in turn, 32 frames apart. A rocket rises with a spark trail. Then a white 5 × 5 flash shows, and a ring of 8 sparks expands. Each spark is a 5 × 5 square. The burst slows down, and the sparks twinkle at the end. Each launch uses a new position and one of 8 colours. At any time, only one launcher has a rocket and only the other launcher has a burst, so the launchers share one rocket unit and one burst unit.
6. **Sparkle stars** (`starry_lhm_sparkles`): five sparkle-shaped stars from two 8 × 8 ROMs, shown at 2 × size. The core is always at full brightness. The arms pulse slowly through the levels 1, 2, 3, 2, and each star has a different phase.
7. **Background stars** (`starry_lhm_starfield`): about 1 in 128 blocks of 2 × 2 pixels is a white star. A hash of the block position, made only of XOR gates, makes the random pattern.
8. **Sky:** dark blue from y = 0 to 415, and a purple horizon glow from y = 416 to 479.

The colours use 2 bits for each channel (RGB222). The outputs agree with the TinyVGA Pmod pinout.

A block diagram of the design and a schematic of each module are in the `diagrams` folder of the repository.

## How to test

1. Connect the TinyVGA Pmod to the output Pmod connector (`uo_out`) of the demo board.
2. Connect a VGA monitor to the TinyVGA Pmod.
3. Set the project clock to 25.175 MHz.
4. Select this project, and then reset it.

The monitor shows a dark blue sky with white stars, five pulsing sparkle stars, and a city skyline with green windows. Fireworks burst in the sky, a shooting star crosses the screen, and the club mascot rises from behind the buildings from time to time.

The project uses no inputs. The `ui_in` and `uio` pins are not used.

You can also test the design in simulation. Paste the Verilog code into VGA Playground (https://vga-playground.com).

| Pin       | Signal |
|-----------|--------|
| uo_out[0] | R1     |
| uo_out[1] | G1     |
| uo_out[2] | B1     |
| uo_out[3] | VSYNC  |
| uo_out[4] | R0     |
| uo_out[5] | G0     |
| uo_out[6] | B0     |
| uo_out[7] | HSYNC  |

## External hardware

- TinyVGA Pmod (https://github.com/mole99/tiny-vga)
- VGA monitor that supports 640 × 480 at 60 Hz
- VGA cable
