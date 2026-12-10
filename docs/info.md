<!---

This file is used to generate your project datasheet. Please fill in the information below and delete any unused
sections.

You can also include images in this folder and reference them in the markdown. Each image must be less than
512 kb in size, and the combined size of all images must be less than 1 MB.
-->

## How it works

![Animated preview of the starry night sky](starry.gif)

This project shows an animated night sky on a VGA monitor. The picture is 640 × 480 pixels at 60 frames per second.

The design has no frame buffer. For each pixel, the logic calculates the colour from the pixel position (`pix_x`, `pix_y`) and a frame counter. The `hvsync_generator` module makes the VGA sync signals and the pixel position.

The picture has five layers. The logic selects the colour in this priority order:

1. **Blanking:** Outside the visible area, all colour outputs are 0.
2. **Shooting star:** A white 6 × 6 pixel square. It starts at x = 0, y = 240. At each frame, it moves 6 pixels to the right and 1 pixel up. When it leaves the screen, it starts again.
3. **Sparkle stars:** Five sparkle-shaped stars. Two 8 × 8 ROMs hold the shape and the bright core. Each ROM pixel shows as a 2 × 2 block, so each star is 14 × 14 pixels. The core is always at full brightness. The arms pulse slowly through the levels 1, 2, 3, 2. The level changes every 32 frames (about 0.5 s). Each star has a different phase, so the stars do not pulse together.
4. **Background stars:** About 1 in 128 blocks of 2 × 2 pixels is a white star. A 20-bit LFSR (x²⁰ + x¹⁷ + 1) makes the random pattern. The LFSR advances on every second pixel. Each odd line replays the line above it, so each star is 2 pixels high. The LFSR restarts with the same seed at each frame, so the stars stay in the same places.
5. **Sky:** Dark blue from y = 0 to 415. A purple horizon glow from y = 416 to 479.

The colours use 2 bits for each channel (RGB222). The outputs agree with the TinyVGA Pmod pinout.

## How to test

1. Connect the TinyVGA Pmod to the output Pmod connector (`uo_out`) of the demo board.
2. Connect a VGA monitor to the TinyVGA Pmod.
3. Set the project clock to 25.175 MHz.
4. Select this project, and then reset it.

The monitor shows a dark blue sky with white stars and five sparkle stars. The sparkle stars pulse slowly. A shooting star crosses the screen from left to right, and then it starts again.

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
