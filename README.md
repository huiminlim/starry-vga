[![gds](https://github.com/huiminlim/starry-vga/actions/workflows/gds.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/gds.yaml)
[![test](https://github.com/huiminlim/starry-vga/actions/workflows/test.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/test.yaml)
[![lint](https://github.com/huiminlim/starry-vga/actions/workflows/lint.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/lint.yaml)
[![docs](https://github.com/huiminlim/starry-vga/actions/workflows/docs.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/docs.yaml)
[![preview](https://github.com/huiminlim/starry-vga/actions/workflows/preview.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/preview.yaml)
[![diagrams](https://github.com/huiminlim/starry-vga/actions/workflows/diagrams.yaml/badge.svg)](https://github.com/huiminlim/starry-vga/actions/workflows/diagrams.yaml)

# Starry VGA

An animated night sky for a VGA monitor, made as a [Tiny Tapeout](https://tinytapeout.com) chip design.
A shooting star, fireworks and a club mascot move above a city skyline. The skyline shows one year of GitHub contributions.

![Starry VGA preview](docs/starry.gif)

The preview is a simulation of the real design. A GitHub Action renders it again after each change of the Verilog code.

| Item         | Value                                                  |
|--------------|--------------------------------------------------------|
| Technology   | GF180MCU, through Tiny Tapeout                         |
| Size         | 1 × 1 tile, about 80 % used                            |
| Clock        | 25.175 MHz                                             |
| Video        | 640 × 480 pixels at 60 Hz, 2 bits per colour (RGB222)  |
| Inputs       | None                                                   |
| Language     | Verilog                                                |
| Top module   | `tt_um_vga_starry_night_lhm`                           |

## What the screen shows

The design draws these layers. If two layers touch the same pixel, the layer that is higher in the list wins.

1. **Skyline:** 53 buildings, one for each week of the author's GitHub contributions in 2021. The height shows the contributions in that week. Each floor is one day, and its windows glow in GitHub greens.
2. **Club mascot:** rises from behind the skyline, overshoots a little, bobs, makes its visor glint, and sinks back down.
3. **Shooting star:** crosses the screen about every 2 seconds.
4. **Fireworks:** two launchers fire in turn. A rocket rises, then a ring of 8 sparks expands in one of 8 colours.
5. **Sparkle stars:** five stars that pulse slowly, each with its own phase.
6. **Background stars:** a fixed random pattern of small white stars.
7. **Sky:** dark blue, with a purple glow at the horizon.

## How it works

The design has no frame buffer. For each pixel, the logic calculates the colour from the pixel position and a frame counter. Most animations take their state from the frame counter, so the design needs few registers and fits in one tile.

```mermaid
flowchart LR
  clk([clk]) --> hv[hvsync_generator]
  hv -- "pix_x, pix_y" --> feat
  hv -- vsync --> fc[frame counter]
  fc -- frame --> feat
  subgraph feat ["Feature modules (1 register stage)"]
    direction TB
    sky[skyline]
    mas[mascot]
    met[meteor]
    fw[fireworks]
    sp[sparkles]
    sf[starfield]
  end
  feat -- "hit, rgb" --> mix[colour mixer]
  mix --> out[output register]
  hv -- "hsync, vsync" --> out
  out --> pins([uo_out])
```

Each feature is a separate module in [`src/project.v`](src/project.v):

| Module                        | Function                                                                  |
|-------------------------------|---------------------------------------------------------------------------|
| `tt_um_vga_starry_night_lhm`  | Top module. Connects the other modules and holds the output register.     |
| `hvsync_generator`            | Makes the VGA sync signals and the pixel position.                        |
| `starry_lhm_frame_counter`    | Adds 1 at each frame. Most animations use it.                             |
| `starry_lhm_skyline`          | Buildings and windows from two ROMs. A counter finds the week column.     |
| `starry_lhm_mascot`           | Mascot logo from a ROM. The ROM holds only the left half (mirror).        |
| `starry_lhm_meteor`           | Shooting star. Its position comes from the frame counter.                 |
| `starry_lhm_fireworks`        | Rockets and bursts. Two launchers share one rocket unit and one burst unit. |
| `starry_lhm_sparkles`         | Five sparkle stars from two 8 × 8 ROMs.                                   |
| `starry_lhm_starfield`        | Background stars from an XOR hash of the pixel position.                  |
| `starry_lhm_mixer`            | Selects the colour of the pixel by priority.                              |

The colour logic has one pipeline register stage, and the outputs are registered. The sync signals have the same delay of 2 clocks, so the picture does not move.

More detail:

- [Project datasheet](docs/info.md): full description of each layer.
- [How Starry VGA draws each pixel](https://htmlpreview.github.io/?https://github.com/huiminlim/starry-vga/blob/main/explain/pixel-logic.html): click a pixel of a simulated frame to see the Verilog code of that layer and the hardware that synthesis makes from it. The page also explains the design patterns, such as racing the beam.
- [Logic paths explained](https://htmlpreview.github.io/?https://github.com/huiminlim/starry-vga/blob/main/explain/logic-paths.html): how the design got from 130 % of a tile to a build that fits, and why it has a pipeline register and an asynchronous reset.
- [Block diagram and module schematics](diagrams/README.md): drawn from the Verilog code by a GitHub Action.
- [3D view of the chip layout](https://huiminlim.github.io/starry-vga/): the result of the latest `gds` run.

## Pinout

The outputs agree with the [TinyVGA Pmod](https://github.com/mole99/tiny-vga) pinout. The design uses no inputs and no bidirectional pins.

| Pin         | Signal | Pin         | Signal |
|-------------|--------|-------------|--------|
| `uo_out[0]` | R1     | `uo_out[4]` | R0     |
| `uo_out[1]` | G1     | `uo_out[5]` | G0     |
| `uo_out[2]` | B1     | `uo_out[6]` | B0     |
| `uo_out[3]` | VSync  | `uo_out[7]` | HSync  |

R1, G1 and B1 are the high bits of each colour.

## Test on the Tiny Tapeout demo board

1. Connect the TinyVGA Pmod to the output Pmod connector (`uo_out`) of the demo board.
2. Connect a VGA monitor to the TinyVGA Pmod.
3. Set the project clock to 25.175 MHz.
4. Select this project, and then reset it.

The monitor then shows the same picture as the preview above.

## Run it on your computer

All commands start in the top folder of the repository.

**Test.** The test simulates 3 frames, checks the sync timing, and compares each frame with the pictures in `test/reference`. You need Icarus Verilog and Python.

```sh
pip install -r test/requirements.txt
cd test
make -B
```

**Lint.** You need Verilator and PyYAML.

```sh
tools/lint.sh
```

**Preview GIF.** You need Verilator and Pillow.

```sh
verilator --cc --exe --build -j 0 -O3 -Wno-fatal -Wno-lint -Wno-style \
  --prefix Vtop --top-module tt_um_vga_starry_night_lhm -Isrc -Mdir sim/obj_dir -o vga_sim \
  src/project.v src/hvsync_generator.v "$PWD/sim/vga_sim.cpp"
mkdir -p sim/frames
./sim/obj_dir/vga_sim 512 3 sim/frames            # 512 frames, keep each third frame
python sim/make_gif.py sim/frames docs/starry.gif 50
```

**Diagrams.** You need Yosys, netlistsvg and PyYAML.

```sh
tools/make_diagrams.sh
```

You can also paste `src/project.v` into [VGA Playground](https://vga-playground.com) and see the picture in your browser.

## GitHub Actions

| Workflow           | When it runs                    | What it does                                                                       |
|--------------------|---------------------------------|------------------------------------------------------------------------------------|
| `gds`              | Each push                       | Builds the chip layout, runs the Tiny Tapeout precheck and the gate-level test, and publishes the 3D viewer. |
| `test`             | Each push                       | Runs the cocotb test and compares the frames with `test/reference`.                |
| `docs`             | Each push                       | Checks `docs/info.md` and builds the datasheet.                                    |
| `lint`             | A change of the Verilog code    | Runs Verilator with all warnings on. The waivers are in `tools/lint.vlt`.          |
| `preview`          | A change of the Verilog code    | Renders `docs/starry.gif` and commits it on the `main` branch.                     |
| `diagrams`         | A change of the Verilog code    | Draws the diagrams in `diagrams/` and commits them on the `main` branch.           |
| `update-reference` | Manual                          | Captures new reference frames after an intended change of the picture.            |
| `fpga`             | Manual                          | Builds a bitstream for the Tiny Tapeout FPGA board.                                |

If you change the picture on purpose, run `update-reference`. If you do not, the `test` workflow fails, because the new frames do not agree with the old reference frames.

## Repository layout

```text
src/        Verilog sources (project.v, hvsync_generator.v)
test/       cocotb test and reference frames
sim/        Verilator harness and GIF script for the preview
tools/      Lint script, lint waivers and diagram script
docs/       Datasheet text (info.md) and the preview GIF
diagrams/   Generated block diagram and schematics
explain/    Explanation pages: pixel logic and logic paths
info.yaml   Tiny Tapeout project settings (title, pins, clock, tiles)
```

## Credits and licence

- Copyright (c) 2026 LHM. Licence: [Apache-2.0](LICENSE).
- The design started from the VGA Playground "stripes" example, Copyright (c) 2024 Uri Shaked, Apache-2.0.
- The repository uses the [Tiny Tapeout Verilog template](https://github.com/TinyTapeout/ttgf-verilog-template).
- The mascot is the logo of the author's club.

## About Tiny Tapeout

Tiny Tapeout is an educational project that makes it easier and cheaper to get a digital or analog design manufactured on a real chip. To learn more, go to https://tinytapeout.com.

- [FAQ](https://tinytapeout.com/faq/)
- [Digital design lessons](https://tinytapeout.com/digital_design/)
- [Build your design locally](https://www.tinytapeout.com/guides/local-hardening/)
- [Community](https://tinytapeout.com/discord)
