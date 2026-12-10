/*
 * Copyright (c) 2026 LHM
 * SPDX-License-Identifier: Apache-2.0
 *
 * Based on the VGA Playground "stripes" example,
 * Copyright (c) 2024 Uri Shaked, Apache-2.0.
 *
 * Starry VGA
 * ==========
 * An animated night sky on a VGA monitor (640 x 480 pixels at 60 Hz, RGB222):
 * a shooting star, twinkling stars, pulsing sparkle stars, fireworks, a club
 * mascot, and a city skyline made from the author's GitHub contribution
 * calendar for 2021 (the year the citrus repo started).
 *
 * The design has no frame buffer. For each pixel, the logic calculates the
 * colour from the pixel position and a frame counter.
 *
 * Modules in this file
 * --------------------
 *   tt_um_vga_starry_night_lhm   Top module. Connects the modules below.
 *   starry_lhm_frame_counter     Counts the frames. Most animations use it.
 *   starry_lhm_meteor            Shooting star.
 *   starry_lhm_starfield         Background stars (XOR hash).
 *   starry_lhm_sparkles          Five pulsing sparkle stars (ROM).
 *   starry_lhm_skyline           53 buildings with lit windows (ROM).
 *   starry_lhm_mixer             Selects the colour of the pixel by priority.
 *   starry_lhm_fireworks         Rockets and bursts.
 *   starry_lhm_mascot            Club mascot that rises behind the skyline.
 *
 * The sync signals and the pixel position come from the hvsync_generator
 * module (hvsync_generator.v).
 *
 * Conventions
 * -----------
 *   pix_x, pix_y   Position of the current pixel: x = 0..799, y = 0..524.
 *                  The visible area is x = 0..639, y = 0..479.
 *                  y = 0 is the top line.
 *   frame          Frame counter (or some of its bits). It adds 1 at each
 *                  frame, thus 60 times per second.
 *   hit            1 when the module draws the current pixel.
 *   rgb            Colour of that pixel: {R[1:0], G[1:0], B[1:0]}.
 *
 * Timing
 * ------
 *   The clock is 25.175 MHz. One clock cycle is one pixel.
 *   Each feature module has one register stage. Its outputs (hit, rgb) are
 *   correct 1 clock after pix_x and pix_y. The top module then stores the
 *   mixed colour in the output register. Thus the colour has a latency of
 *   2 clocks. The top module gives the sync signals the same latency.
 *
 * Reset
 * -----
 *   rst_n is active low. The frame counter, the column counters of the
 *   skyline and the hvsync_generator module have an asynchronous reset.
 *   The pipeline registers have no reset. Their values are correct after
 *   2 clocks.
 */

`default_nettype none

// ---------------------------------------------------------------------------
// Top module
// ---------------------------------------------------------------------------
// Connects the sync generator, the feature modules and the colour mixer.
// The design uses no inputs: ui_in, uio_in and ena have no function.
// All bidirectional pins are inputs (uio_oe = 0).
module tt_um_vga_starry_night_lhm(
  input  wire [7:0] ui_in,    // Dedicated inputs (not used)
  output wire [7:0] uo_out,   // Dedicated outputs: VGA signals, see below
  input  wire [7:0] uio_in,   // IOs: Input path (not used)
  output wire [7:0] uio_out,  // IOs: Output path (always 0)
  output wire [7:0] uio_oe,   // IOs: Enable path (always 0 = all inputs)
  input  wire       ena,      // Always 1 when the design has power (not used)
  input  wire       clk,      // Pixel clock, 25.175 MHz
  input  wire       rst_n     // Reset, active low
);

  // VGA signals
  wire hsync;                // Horizontal sync, active low
  wire vsync;                // Vertical sync, active low
  wire [1:0] R;              // Mixed colour of the pixel, 2 bits per channel
  wire [1:0] G;
  wire [1:0] B;
  wire video_active;         // 1 in the visible area (640 x 480)
  wire [9:0] pix_x;          // 0..799
  wire [9:0] pix_y;          // 0..524

  // Pipeline: the colour logic has 2 stages.
  //   stage 1: each module calculates its position and stores the result
  //   stage 2: ROM lookups, comparisons and the colour mixer, then the
  //            output register
  // The sync signals have the same delay of 2 clocks, so the picture does
  // not change. No register in the pipeline needs a reset.
  reg       hsync_d, vsync_d, active_d, horizon_d;
  reg [7:0] uo_reg;
  always @(posedge clk) begin
    hsync_d   <= hsync;
    vsync_d   <= vsync;
    active_d  <= video_active;
    horizon_d <= (pix_y >= 10'd416);     // the horizon glow band of the sky
    // TinyVGA Pmod pinout: bit 7 = HSync, bit 3 = VSync.
    // R1, G1, B1 are the high bits of the colour. R0, G0, B0 are the low bits.
    uo_reg    <= {hsync_d, B[0], G[0], R[0], vsync_d, B[1], G[1], R[1]};
  end
  assign uo_out = uo_reg;

  // Unused outputs assigned to 0.
  assign uio_out = 0;
  assign uio_oe  = 0;

  // Suppress unused signals warning
  wire _unused_ok = &{ena, ui_in, uio_in};

  hvsync_generator hvsync_gen(
    .clk(clk),
    .reset(~rst_n),
    .hsync(hsync),
    .vsync(vsync),
    .display_on(video_active),
    .hpos(pix_x),
    .vpos(pix_y)
  );

  // ---------- Building blocks ----------
  // Each feature is a separate module. The top module only connects them,
  // so the diagrams workflow can draw it as a block diagram.
  // Each module gives a "hit" flag (the module draws this pixel) and,
  // if the colour is not always white, a 6-bit colour.

  wire [10:0] frame;
  starry_lhm_frame_counter frame_counter (
    .vsync(vsync), .rst_n(rst_n), .frame(frame)
  );

  wire is_star;
  starry_lhm_meteor meteor (
    .clk(clk), .frame(frame[6:0]), .pix_x(pix_x), .pix_y(pix_y), .hit(is_star)
  );

  wire is_bg_star;
  starry_lhm_starfield starfield (
    .clk(clk), .pix_x(pix_x), .pix_y(pix_y), .hit(is_bg_star)
  );

  wire       is_rom_star;
  wire [5:0] rom_rgb;
  starry_lhm_sparkles sparkles (
    .clk(clk), .pix_x(pix_x), .pix_y(pix_y), .frame(frame[9:0]), .hit(is_rom_star), .rgb(rom_rgb)
  );

  wire       is_fw;
  wire [5:0] fw_rgb;
  starry_lhm_fireworks fireworks (
    .clk(clk), .pix_x(pix_x), .pix_y(pix_y), .frame(frame[9:0]), .hit(is_fw), .rgb(fw_rgb)
  );

  wire       is_mascot;
  wire [5:0] mascot_rgb;
  starry_lhm_mascot mascot (
    .clk(clk), .frame(frame),
    .pix_x(pix_x), .pix_y(pix_y), .hit(is_mascot), .rgb(mascot_rgb)
  );

  wire       is_bldg;
  wire [5:0] bldg_rgb;
  starry_lhm_skyline skyline (
    .clk(clk), .rst_n(rst_n), .pix_x(pix_x), .pix_y(pix_y), .hit(is_bldg), .rgb(bldg_rgb)
  );

  starry_lhm_mixer mixer (
    .video_active(active_d), .horizon(horizon_d),
    .is_bldg(is_bldg),         .bldg_rgb(bldg_rgb),
    .is_mascot(is_mascot),     .mascot_rgb(mascot_rgb),
    .is_star(is_star),
    .is_fw(is_fw),             .fw_rgb(fw_rgb),
    .is_rom_star(is_rom_star), .rom_rgb(rom_rgb),
    .is_bg_star(is_bg_star),
    .R(R), .G(G), .B(B)
  );

endmodule


// ---------------------------------------------------------------------------
// Frame counter
// ---------------------------------------------------------------------------
// Adds 1 at each frame (60 per second). Most animations take their state
// from this counter, so they need no registers of their own.
// The clock of this counter is vsync, not clk: the counter adds 1 at the
// rising edge of vsync, which is the end of the vertical sync pulse.
// The counter goes back to 0 after 2048 frames (about 34 s).
module starry_lhm_frame_counter(
  input  wire        vsync,   // Vertical sync from hvsync_generator (the clock)
  input  wire        rst_n,   // Asynchronous reset, active low
  output reg  [10:0] frame    // Frame number, 0..2047
);
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) frame <= 11'd0;
    else        frame <= frame + 11'd1;
  end
endmodule


// ---------------------------------------------------------------------------
// Shooting star (meteor)
// ---------------------------------------------------------------------------
// A white square of 6 x 6 pixels. Its position comes from the frame counter,
// so the meteor needs no position registers.
// In each 128-frame cycle (about 2 s), the meteor starts at x = 0, y = 240.
// At each frame, it moves 5 pixels to the right and 1 pixel up.
module starry_lhm_meteor(
  input  wire       clk,
  input  wire [6:0] frame,    // Low 7 bits of the frame counter
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  output reg        hit       // 1 = this pixel is in the meteor (registered)
);
  localparam [9:0] STAR_SIZE = 10'd6;      // 6 x 6 pixels

  wire [9:0] star_x = {1'b0, frame, 2'b00} + {3'b000, frame};   // 5 x frame
  wire [9:0] star_y = 10'd240 - {3'b000, frame};

  // One subtraction per axis: the difference is less than the size only
  // when the pixel is inside the square (a negative result wraps to a large number).
  wire [9:0] mdx = pix_x - star_x;
  wire [9:0] mdy = pix_y - star_y;
  always @(posedge clk) hit <= (mdx < STAR_SIZE) && (mdy < STAR_SIZE);
endmodule


// ---------------------------------------------------------------------------
// Background stars
// ---------------------------------------------------------------------------
// Each star is a white block of 2 x 2 pixels. A hash of the block position
// decides if a block is a star. The hash uses only XOR gates (an xorshift
// sequence) and no state, so the pattern is the same in each frame.
// About 1 block in 128 is a star.
module starry_lhm_starfield(
  input  wire       clk,
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  output reg        hit       // 1 = this pixel is in a star (registered)
);
  wire [17:0] h0 = {pix_y[9:1], pix_x[9:1]};   // 2 x 2 block position
  wire [17:0] h1 = h0 ^ (h0 << 5);
  wire [17:0] h2 = h1 ^ (h1 >> 7);
  wire [17:0] h3 = h2 ^ (h2 << 3);
  wire [17:0] h4 = h3 ^ (h3 >> 7);
  always @(posedge clk) hit <= (h4[6:0] == 7'b011_1111);
endmodule


// ---------------------------------------------------------------------------
// Sparkle stars
// ---------------------------------------------------------------------------
// Five sparkle-shaped stars at fixed places. Two 8 x 8 ROMs hold the shape
// and the bright core. The arms pulse slowly, and each star has its own
// phase. The colour is blue-white: red = green = level, blue = 3.
module starry_lhm_sparkles(
  input  wire       clk,
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  input  wire [9:0] frame,    // Only bits [6:5] set the pulse step
  output wire       hit,      // 1 = this pixel is in a sparkle (registered)
  output wire [5:0] rgb       // Colour of the sparkle pixel (registered)
);
  // ROM 1: 8x8 sparkle shape. 1 = star pixel. The left bit is column 0.
  function [7:0] shape_row(input [2:0] r);
    case (r)
      3'd0: shape_row = 8'b0001_0000;
      3'd1: shape_row = 8'b0001_0000;
      3'd2: shape_row = 8'b0011_1000;
      3'd3: shape_row = 8'b1111_1110;
      3'd4: shape_row = 8'b0011_1000;
      3'd5: shape_row = 8'b0001_0000;
      3'd6: shape_row = 8'b0001_0000;
      default: shape_row = 8'b0000_0000;
    endcase
  endfunction

  // ROM 2: bright core of the sparkle
  function [7:0] core_row(input [2:0] r);
    case (r)
      3'd2: core_row = 8'b0001_0000;
      3'd3: core_row = 8'b0011_1000;
      3'd4: core_row = 8'b0001_0000;
      default: core_row = 8'b0000_0000;
    endcase
  endfunction

  // The screen is a grid of 16x16 cells: 40 columns x 30 rows.
  // Each ROM pixel shows as a 2x2 block, so each sparkle is 14 x 14 pixels.
  wire [5:0] cell_x = pix_x[9:4];
  wire [5:0] cell_y = pix_y[9:4];
  wire [2:0] col    = pix_x[3:1];
  wire [2:0] row    = pix_y[3:1];

  // Five sparkle stars at fixed cells. Each star has its own phase.
  wire hit0 = (cell_x == 6'd5)  && (cell_y == 6'd3);
  wire hit1 = (cell_x == 6'd26) && (cell_y == 6'd5);
  wire hit2 = (cell_x == 6'd15) && (cell_y == 6'd11);
  wire hit3 = (cell_x == 6'd34) && (cell_y == 6'd17);
  wire hit4 = (cell_x == 6'd9)  && (cell_y == 6'd16);
  wire in_star_cell = hit0 | hit1 | hit2 | hit3 | hit4;
  wire [1:0] phase  = hit1 ? 2'd1 : hit2 ? 2'd2 : hit3 ? 2'd3 : hit4 ? 2'd1 : 2'd0;

  wire [7:0] s_row    = shape_row(row);
  wire [7:0] c_row    = core_row(row);
  wire       on_shape = s_row[3'd7 - col];
  wire       on_core  = c_row[3'd7 - col];

  // Gentle pulse of the arms: level 1, 2, 3, 2, ... every 32 frames (about 0.5 s).
  // The core is always at full brightness.
  wire [1:0] step      = frame[6:5] + phase;
  wire [1:0] arm_level = (step == 2'd0) ? 2'd1 :
                         (step == 2'd1) ? 2'd2 :
                         (step == 2'd2) ? 2'd3 : 2'd2;
  wire [1:0] rom_level   = on_core ? 2'd3 : arm_level;
  wire       is_rom_star = in_star_cell && on_shape;

  reg       hit_r;
  reg [1:0] level_r;
  always @(posedge clk) begin
    hit_r   <= is_rom_star;
    level_r <= rom_level;
  end
  assign hit = hit_r;
  assign rgb = {level_r, level_r, 2'b11};
endmodule


// ---------------------------------------------------------------------------
// Skyline: GitHub contributions in 2021
// ---------------------------------------------------------------------------
// One building for each week (53 weeks). Each building is 11 pixels wide
// with a 1-pixel gap, so the skyline is 636 pixels wide (x = 0 to 635).
// The building height comes from the total contributions in that week.
// Each floor (8 pixels) is one day of the week. Its windows show the
// contribution level of that day in GitHub greens.
module starry_lhm_skyline(
  input  wire       clk,
  input  wire       rst_n,    // Asynchronous reset of the column counters
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  output wire       hit,      // 1 = this pixel is in a building (registered)
  output wire [5:0] rgb       // Wall, roof or window colour (registered)
);

  // Column counters for the current pixel: week = x / 12, wx = x % 12.
  // No divider is necessary. The reset is asynchronous and sets all bits
  // to 0, so the counters have a known value in all simulations.
  reg [5:0] week;                          // 0..52 = building
  reg [3:0] wx;                            // 0..10 = building, 11 = gap
  always @(posedge clk, negedge rst_n) begin
    if (~rst_n) begin
      week <= 6'd0;
      wx   <= 4'd0;
    end else if (pix_x == 10'd799) begin   // the next pixel is x = 0
      week <= 6'd0;
      wx   <= 4'd0;
    end else if (wx == 4'd11) begin
      week <= week + 6'd1;
      wx   <= 4'd0;
    end else begin
      wx   <= wx + 4'd1;
    end
  end

  // ROM: the top row of each building (height - 1), in pixels above the bottom edge
  function [6:0] bldg_top(input [5:0] w);
    case (w)
      6'd0: bldg_top = 7'd5;
      6'd1: bldg_top = 7'd45;
      6'd2: bldg_top = 7'd31;
      6'd3: bldg_top = 7'd53;
      6'd4: bldg_top = 7'd48;
      6'd5: bldg_top = 7'd41;
      6'd6: bldg_top = 7'd63;
      6'd7: bldg_top = 7'd70;
      6'd8: bldg_top = 7'd82;
      6'd9: bldg_top = 7'd57;
      6'd10: bldg_top = 7'd76;
      6'd11: bldg_top = 7'd68;
      6'd12: bldg_top = 7'd70;
      6'd13: bldg_top = 7'd77;
      6'd14: bldg_top = 7'd95;
      6'd15: bldg_top = 7'd74;
      6'd16: bldg_top = 7'd18;
      6'd17: bldg_top = 7'd53;
      6'd18: bldg_top = 7'd83;
      6'd19: bldg_top = 7'd82;
      6'd20: bldg_top = 7'd62;
      6'd21: bldg_top = 7'd54;
      6'd22: bldg_top = 7'd63;
      6'd23: bldg_top = 7'd72;
      6'd24: bldg_top = 7'd69;
      6'd25: bldg_top = 7'd22;
      6'd26: bldg_top = 7'd18;
      6'd27: bldg_top = 7'd5;
      6'd28: bldg_top = 7'd25;
      6'd29: bldg_top = 7'd37;
      6'd30: bldg_top = 7'd63;
      6'd31: bldg_top = 7'd14;
      6'd32: bldg_top = 7'd5;
      6'd33: bldg_top = 7'd5;
      6'd34: bldg_top = 7'd36;
      6'd35: bldg_top = 7'd42;
      6'd36: bldg_top = 7'd48;
      6'd37: bldg_top = 7'd46;
      6'd38: bldg_top = 7'd33;
      6'd39: bldg_top = 7'd20;
      6'd40: bldg_top = 7'd32;
      6'd41: bldg_top = 7'd24;
      6'd42: bldg_top = 7'd5;
      6'd43: bldg_top = 7'd16;
      6'd44: bldg_top = 7'd24;
      6'd45: bldg_top = 7'd5;
      6'd46: bldg_top = 7'd20;
      6'd47: bldg_top = 7'd34;
      6'd48: bldg_top = 7'd26;
      6'd49: bldg_top = 7'd35;
      6'd50: bldg_top = 7'd34;
      6'd51: bldg_top = 7'd32;
      6'd52: bldg_top = 7'd37;
      default: bldg_top = 7'd0;
    endcase
  endfunction

  // ROM: contribution level (0..3) of each day, 2 bits per day.
  // Bits [2d+1:2d] = day d (0 = Sunday). Thus each value reads
  // Saturday .. Sunday from left to right.
  function [13:0] week_lv(input [5:0] w);
    case (w)
      6'd0: week_lv = 14'b00000000000000;
      6'd1: week_lv = 14'b00000100110100;
      6'd2: week_lv = 14'b01010101000000;
      6'd3: week_lv = 14'b00010101011110;
      6'd4: week_lv = 14'b11000001010101;
      6'd5: week_lv = 14'b00000001011001;
      6'd6: week_lv = 14'b01110101001010;
      6'd7: week_lv = 14'b10110101101001;
      6'd8: week_lv = 14'b11011010011011;
      6'd9: week_lv = 14'b01000101101001;
      6'd10: week_lv = 14'b10011110111010;
      6'd11: week_lv = 14'b00100101110110;
      6'd12: week_lv = 14'b11010111100001;
      6'd13: week_lv = 14'b01010111111001;
      6'd14: week_lv = 14'b11110101100100;
      6'd15: week_lv = 14'b00101001110111;
      6'd16: week_lv = 14'b00010000000001;
      6'd17: week_lv = 14'b10010110010000;
      6'd18: week_lv = 14'b01101101101111;
      6'd19: week_lv = 14'b10011011011011;
      6'd20: week_lv = 14'b10001010001001;
      6'd21: week_lv = 14'b00010110010110;
      6'd22: week_lv = 14'b01011010100101;
      6'd23: week_lv = 14'b01111011011001;
      6'd24: week_lv = 14'b01100101101100;
      6'd25: week_lv = 14'b00000101010000;
      6'd26: week_lv = 14'b00000000000100;
      6'd27: week_lv = 14'b00000000000000;
      6'd28: week_lv = 14'b00000001000000;
      6'd29: week_lv = 14'b00001000010000;
      6'd30: week_lv = 14'b01100010001101;
      6'd31: week_lv = 14'b00000000000001;
      6'd32: week_lv = 14'b00000000000000;
      6'd33: week_lv = 14'b00000000000000;
      6'd34: week_lv = 14'b10010000000000;
      6'd35: week_lv = 14'b01010101010001;
      6'd36: week_lv = 14'b11100000000000;
      6'd37: week_lv = 14'b10010100010101;
      6'd38: week_lv = 14'b00000101010101;
      6'd39: week_lv = 14'b00000100000000;
      6'd40: week_lv = 14'b00000000000110;
      6'd41: week_lv = 14'b00000001010000;
      6'd42: week_lv = 14'b00000000000000;
      6'd43: week_lv = 14'b00000000000001;
      6'd44: week_lv = 14'b00000100000000;
      6'd45: week_lv = 14'b00000000000000;
      6'd46: week_lv = 14'b00000001000100;
      6'd47: week_lv = 14'b01000000100001;
      6'd48: week_lv = 14'b00000000000100;
      6'd49: week_lv = 14'b01000000010101;
      6'd50: week_lv = 14'b00010001000101;
      6'd51: week_lv = 14'b01000100010101;
      6'd52: week_lv = 14'b00010001010101;
      default: week_lv = 14'd0;
    endcase
  endfunction

  wire       in_week = (week <= 6'd52) && (wx != 4'd11);
  wire [6:0] top     = bldg_top(week);
  wire [9:0] ry      = 10'd479 - pix_y;              // height above the bottom edge
  wire       low     = (ry[9:7] == 3'd0);            // ry < 128
  wire       is_bldg = in_week && low && (ry[6:0] <= top);
  wire       is_roof = in_week && low && (ry[6:0] == top);

  // Windows: one floor every 8 pixels. Each floor shows one day of the week.
  // The floor that contains the roof has no windows.
  wire [3:0]  floor_n  = ry[6:3];
  wire [3:0]  floor_m7 = floor_n - 4'd7;
  wire [2:0]  day      = (floor_n >= 4'd7) ? floor_m7[2:0] : floor_n[2:0];
  wire [13:0] lv_bits  = week_lv(week);
  wire [1:0]  day_lv   = (day == 3'd0) ? lv_bits[1:0]  :
                         (day == 3'd1) ? lv_bits[3:2]  :
                         (day == 3'd2) ? lv_bits[5:4]  :
                         (day == 3'd3) ? lv_bits[7:6]  :
                         (day == 3'd4) ? lv_bits[9:8]  :
                         (day == 3'd5) ? lv_bits[11:10] : lv_bits[13:12];
  wire        win_x    = (wx == 4'd2) || (wx == 4'd3) || (wx == 4'd7) || (wx == 4'd8);
  wire        win_y    = (ry[2:0] >= 3'd2) && (ry[2:0] <= 3'd4) && (floor_n < top[6:3]);
  wire        is_win   = is_bldg && win_x && win_y;

  // Building walls are slate blue, with a light roof edge.
  // GitHub greens: level 1 medium, level 3 bright. Unlit windows are dark.
  wire [5:0] win_rgb  = (day_lv == 2'd0) ? 6'b00_00_01 :
                        (day_lv == 2'd1) ? 6'b00_10_00 :
                        (day_lv == 2'd2) ? 6'b00_11_01 : 6'b10_11_10;

  reg       hit_r;
  reg [5:0] rgb_r;
  always @(posedge clk) begin
    hit_r <= is_bldg;
    rgb_r <= is_win  ? win_rgb :
             is_roof ? 6'b10_10_11 : 6'b01_01_10;
  end
  assign hit = hit_r;
  assign rgb = rgb_r;
endmodule


// ---------------------------------------------------------------------------
// Colour mixer
// ---------------------------------------------------------------------------
// Selects the colour of the current pixel by priority:
// blanking -> skyline -> mascot -> meteor -> fireworks -> sparkle -> star -> sky
// This module has no registers. All inputs must have the same latency
// (1 clock after pix_x and pix_y).
module starry_lhm_mixer(
  input  wire       video_active,   // 0 = blanking: the outputs are black
  input  wire       horizon,        // 1 = the pixel is in the horizon glow band
  input  wire       is_bldg,        // Skyline
  input  wire [5:0] bldg_rgb,
  input  wire       is_mascot,      // Club mascot
  input  wire [5:0] mascot_rgb,
  input  wire       is_star,        // Shooting star (always white)
  input  wire       is_fw,          // Fireworks
  input  wire [5:0] fw_rgb,
  input  wire       is_rom_star,    // Sparkle stars
  input  wire [5:0] rom_rgb,
  input  wire       is_bg_star,     // Background stars (always white)
  output wire [1:0] R,              // Colour of the pixel, 2 bits per channel
  output wire [1:0] G,
  output wire [1:0] B
);
  // Sky: solid colour bands, no dithering
  //   y   0..415 : dark blue      (0,0,1)
  //   y 416..479 : horizon glow   (1,0,1)
  wire [5:0] sky_rgb = horizon ? 6'b01_00_01 : 6'b00_00_01;

  wire [5:0] rgb = is_bldg     ? bldg_rgb :
                   is_mascot   ? mascot_rgb :
                   is_star     ? 6'b11_11_11 :
                   is_fw       ? fw_rgb :
                   is_rom_star ? rom_rgb :
                   is_bg_star  ? 6'b11_11_11 : sky_rgb;

  assign R = video_active ? rgb[5:4] : 2'b00;
  assign G = video_active ? rgb[3:2] : 2'b00;
  assign B = video_active ? rgb[1:0] : 2'b00;
endmodule


// ---------------------------------------------------------------------------
// Fireworks
// ---------------------------------------------------------------------------
// Two launchers, 32 frames apart. Each launcher repeats a 64-frame cycle:
// a rocket rises for 16 frames, the burst grows for 32 frames, and then
// the launcher waits for 16 frames. The two bursts never overlap, so both
// launchers share one burst unit. Each new launch uses the next position
// and colour from the tables.
// Stage 1 stores the distances from the burst centre and the rocket flags.
// Stage 2 (after the registers) finds the sparks and the colour.
module starry_lhm_fireworks(
  input  wire       clk,
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  input  wire [9:0] frame,    // Low 10 bits of the frame counter
  output wire       hit,      // 1 = this pixel is in a rocket, flash or spark
  output wire [5:0] rgb       // Colour of the firework pixel
);

  // ROM: burst centre {x, y}. Entries 0-7: launcher 0, entries 8-15: launcher 1.
  function [19:0] fw_pos(input [3:0] i);
    case (i)
      4'd0: fw_pos = {10'd150, 10'd120};
      4'd1: fw_pos = {10'd470, 10'd100};
      4'd2: fw_pos = {10'd320, 10'd170};
      4'd3: fw_pos = {10'd90, 10'd90};
      4'd4: fw_pos = {10'd560, 10'd150};
      4'd5: fw_pos = {10'd240, 10'd80};
      4'd6: fw_pos = {10'd400, 10'd140};
      4'd7: fw_pos = {10'd520, 10'd190};
      4'd8: fw_pos = {10'd260, 10'd150};
      4'd9: fw_pos = {10'd110, 10'd170};
      4'd10: fw_pos = {10'd380, 10'd95};
      4'd11: fw_pos = {10'd560, 10'd80};
      4'd12: fw_pos = {10'd200, 10'd190};
      4'd13: fw_pos = {10'd450, 10'd160};
      4'd14: fw_pos = {10'd330, 10'd110};
      4'd15: fw_pos = {10'd70, 10'd130};
      default: fw_pos = 20'd0;
    endcase
  endfunction

  // ROM: {burst radius r, r x cos 45}. The burst is fast at first, then slower.
  function [11:0] fw_r(input [4:0] t);
    case (t)
      5'd0: fw_r = {6'd0, 6'd0};
      5'd1: fw_r = {6'd4, 6'd3};
      5'd2: fw_r = {6'd8, 6'd6};
      5'd3: fw_r = {6'd11, 6'd9};
      5'd4: fw_r = {6'd15, 6'd12};
      5'd5: fw_r = {6'd18, 6'd14};
      5'd6: fw_r = {6'd22, 6'd17};
      5'd7: fw_r = {6'd25, 6'd19};
      5'd8: fw_r = {6'd28, 6'd21};
      5'd9: fw_r = {6'd31, 6'd24};
      5'd10: fw_r = {6'd34, 6'd25};
      5'd11: fw_r = {6'd36, 6'd26};
      5'd12: fw_r = {6'd39, 6'd29};
      5'd13: fw_r = {6'd41, 6'd30};
      5'd14: fw_r = {6'd43, 6'd32};
      5'd15: fw_r = {6'd45, 6'd33};
      5'd16: fw_r = {6'd47, 6'd35};
      5'd17: fw_r = {6'd49, 6'd36};
      5'd18: fw_r = {6'd51, 6'd38};
      5'd19: fw_r = {6'd53, 6'd39};
      5'd20: fw_r = {6'd54, 6'd40};
      5'd21: fw_r = {6'd56, 6'd41};
      5'd22: fw_r = {6'd57, 6'd42};
      5'd23: fw_r = {6'd58, 6'd43};
      5'd24: fw_r = {6'd59, 6'd44};
      5'd25: fw_r = {6'd60, 6'd44};
      5'd26: fw_r = {6'd60, 6'd44};
      5'd27: fw_r = {6'd61, 6'd45};
      5'd28: fw_r = {6'd61, 6'd45};
      5'd29: fw_r = {6'd62, 6'd46};
      5'd30: fw_r = {6'd62, 6'd46};
      5'd31: fw_r = {6'd62, 6'd46};
      default: fw_r = 12'd0;
    endcase
  endfunction

  // Colour palette: bright colours that stand out on the dark blue sky.
  // Red, gold, green, cyan, magenta, white, pink, orange
  function [5:0] fw_colour(input [2:0] c);
    case (c)
      3'd0: fw_colour = 6'b11_01_01;
      3'd1: fw_colour = 6'b11_11_00;
      3'd2: fw_colour = 6'b01_11_01;
      3'd3: fw_colour = 6'b01_11_11;
      3'd4: fw_colour = 6'b11_01_11;
      3'd5: fw_colour = 6'b11_11_11;
      3'd6: fw_colour = 6'b11_10_11;
      default: fw_colour = 6'b11_10_00;
    endcase
  endfunction

  // ----- Launcher state (changes once per frame) -----
  wire [9:0]  f1     = frame + 10'd32;     // launcher 1 runs 32 frames later
  wire [5:0]  age0   = frame[5:0];
  wire [5:0]  age1   = f1[5:0];
  wire [3:0]  lnch0  = frame[9:6];
  wire [3:0]  lnch1  = f1[9:6];

  // Launcher 0 bursts at ages 16..47. At all other times, launcher 1 bursts.
  // At any time, at most one launcher has a rising rocket, and it is always
  // the launcher that does not burst. So one rocket unit and one burst unit
  // are sufficient.
  wire        sel   = !((age0 >= 6'd16) && (age0 < 6'd48));
  wire [5:0]  age   = sel ? age1 : age0;
  wire [19:0] pos   = fw_pos(sel ? {1'b1, lnch1[2:0]} : {1'b0, lnch0[2:0]});
  wire [2:0]  cidx  = sel ? (lnch1[2:0] + 3'd4) : lnch0[2:0];
  wire [5:0]  base  = fw_colour(cidx);
  wire [4:0]  t     = age[4:0] - 5'd16;    // 0..31 during the burst
  wire [11:0] rr    = fw_r(t);
  wire [5:0]  r     = rr[11:6];
  wire [5:0]  ra    = rr[5:0];

  wire [9:0]  cx    = pos[19:10];
  wire [9:0]  cy    = pos[9:0];

  // Rocket of the other launcher: rises 8 pixels per frame and arrives at
  // its burst centre at age 15. A short trail flickers below the head.
  wire [5:0]  rage  = sel ? age0 : age1;
  wire [19:0] rpos  = fw_pos(sel ? {1'b0, lnch0[2:0]} : {1'b1, lnch1[2:0]});
  wire [9:0]  ry    = rpos[9:0] + {3'd0, (4'd15 - rage[3:0]), 3'd0} + 10'd8;
  wire [9:0]  rx    = rpos[19:10];

  // ----- Per-pixel logic, stage 1: distances -----
  // Distance from the burst centre. For a negative difference, the logic
  // inverts the bits (no second adder), which gives the distance minus 1.
  // Thus the sparks on the left and top sides are 1 pixel nearer the centre.
  wire [10:0] sx    = {1'b0, pix_x} - {1'b0, cx};
  wire [10:0] sy    = {1'b0, pix_y} - {1'b0, cy};
  wire [10:0] ax    = sx ^ {11{sx[10]}};
  wire [10:0] ay    = sy ^ {11{sy[10]}};

  wire [9:0]  dyr   = pix_y - ry;          // rows below the rocket head
  wire [9:0]  dxr   = pix_x - rx;
  wire        r_on  = (rage < 6'd16) && (dxr < 10'd2);

  reg [6:0] dx, dy;
  reg       close, rocket, trail, chk_bit;
  always @(posedge clk) begin
    dx      <= ax[6:0];
    dy      <= ay[6:0];
    close   <= (ax[10:7] == 4'd0) && (ay[10:7] == 4'd0);   // both < 128
    rocket  <= r_on && (dyr < 10'd4);
    trail   <= r_on && (dyr >= 10'd4) && (dyr < 10'd14) && pix_y[1];
    chk_bit <= pix_x[1] ^ pix_y[1];
  end

  // ----- Per-pixel logic, stage 2: sparks -----
  // 1 when a is within 2 of b
  function near2(input [6:0] a, input [5:0] b);
    reg [7:0] d;
    begin
      d = {1'b0, a} - {2'b00, b} + 8'd2;   // 0..4 when |a - b| <= 2
      near2 = (d <= 8'd4);
    end
  endfunction

  wire        cx_hit = (dx < 7'd3);        // the centre column
  wire        cy_hit = (dy < 7'd3);        // the centre row

  // 8 sparks: directions 0, 45 and 90 degrees in each quadrant.
  // Each spark is a 5 x 5 square.
  wire        spark = (near2(dx, r)  && cy_hit) || (cx_hit && near2(dy, r)) ||
                      (near2(dx, ra) && near2(dy, ra));
  wire        ring  = close && (r > 6'd5) && spark;

  // White flash at the centre for the first 4 frames of the burst
  wire        flash = close && (t < 5'd4) && cx_hit && cy_hit;

  // The sparks keep full brightness. Near the end, they twinkle.
  wire        late    = (t >= 5'd20);
  wire        twinkle = !late || (chk_bit ^ frame[0]);

  assign hit = rocket || trail || flash || (ring && twinkle);
  assign rgb = rocket ? 6'b11_11_10 :
               trail  ? 6'b11_10_00 :
               flash  ? 6'b11_11_11 : base;

endmodule


// ---------------------------------------------------------------------------
// Club mascot
// ---------------------------------------------------------------------------
// The mascot rises from behind the skyline at a random place and time,
// overshoots a little, bobs up and down, makes its visor glint, and then
// sinks back down. One appearance in each 256-frame cycle (about 4.3 s).
// Stage 1 stores the position of the pixel in the logo box.
// Stage 2 (after the registers) reads the logo ROM.
module starry_lhm_mascot(
  input  wire        clk,
  input  wire [10:0] frame,   // Full frame counter
  input  wire [9:0]  pix_x,
  input  wire [9:0]  pix_y,
  output wire        hit,     // 1 = this pixel is in the mascot
  output wire [5:0]  rgb      // Colour of the mascot pixel
);

  // 20 x 24 pixel art, 2 bits per pixel. The logo is mirror-symmetric, so the
  // ROM holds only the left 10 columns. Column 0 is bits [1:0].
  // 0 = transparent, 1 = outline, 2 = white, 3 = cyan
  function [19:0] logo_row(input [4:0] r);
    case (r)
      5'd0: logo_row = 20'hC0000;  // .........c|c.........
      5'd1: logo_row = 20'hCA000;  // ......ww.c|c.ww......
      5'd2: logo_row = 20'h00A00;  // ....ww....|....ww....
      5'd3: logo_row = 20'h50080;  // ...w....kk|kk....w...
      5'd4: logo_row = 20'hA5020;  // ..w...kkww|wwkk...w..
      5'd5: logo_row = 20'hAA420;  // ..w..kwwww|wwwwk..w..
      5'd6: logo_row = 20'h55520;  // ..w.kkkkkk|kkkkkk.w..
      5'd7: logo_row = 20'hFBD08;  // .w..kccwcc|ccwcck..w.
      5'd8: logo_row = 20'hFED08;  // .w..kcwccc|cccwck..w.
      5'd9: logo_row = 20'h55508;  // .w..kkkkkk|kkkkkk..w.
      5'd10: logo_row = 20'hAA41D;  // kck..kwwww|wwwwk..kck
      5'd11: logo_row = 20'h9A419;  // kwk..kwwkw|wkwwk..kwk
      5'd12: logo_row = 20'h6A464;  // .kwk.kwwwk|kwwwk.kwk.
      5'd13: logo_row = 20'hA5190;  // ..kwk.kkww|wwkk.kwk..
      5'd14: logo_row = 20'h54640;  // ...kwk.kkk|kkk.kwk...
      5'd15: logo_row = 20'hA9900;  // ....kwkwww|wwwkwk....
      5'd16: logo_row = 20'hAA400;  // .....kwwww|wwwwk.....
      5'd17: logo_row = 20'hA9000;  // ......kwww|wwwk......
      5'd18: logo_row = 20'hA9000;  // ......kwww|wwwk......
      5'd19: logo_row = 20'hA9000;  // ......kwww|wwwk......
      5'd20: logo_row = 20'hA4000;  // .......kww|wwk.......
      5'd21: logo_row = 20'h64000;  // .......kwk|kwk.......
      5'd22: logo_row = 20'h64000;  // .......kwk|kwk.......
      5'd23: logo_row = 20'h14000;  // .......kk.|.kk.......
      default: logo_row = 20'h0;
    endcase
  endfunction

  // Rise: ease-out with a small overshoot ("boing"), then settle at 160 pixels
  function [7:0] rise_tab(input [4:0] t);
    case (t)
      5'd0: rise_tab = 8'd0;
      5'd1: rise_tab = 8'd23;
      5'd2: rise_tab = 8'd44;
      5'd3: rise_tab = 8'd64;
      5'd4: rise_tab = 8'd81;
      5'd5: rise_tab = 8'd96;
      5'd6: rise_tab = 8'd110;
      5'd7: rise_tab = 8'd123;
      5'd8: rise_tab = 8'd133;
      5'd9: rise_tab = 8'd143;
      5'd10: rise_tab = 8'd151;
      5'd11: rise_tab = 8'd157;
      5'd12: rise_tab = 8'd163;
      5'd13: rise_tab = 8'd167;
      5'd14: rise_tab = 8'd171;
      5'd15: rise_tab = 8'd173;
      5'd16: rise_tab = 8'd175;
      5'd17: rise_tab = 8'd176;
      5'd18: rise_tab = 8'd176;
      5'd19: rise_tab = 8'd176;
      5'd20: rise_tab = 8'd175;
      5'd21: rise_tab = 8'd174;
      5'd22: rise_tab = 8'd172;
      5'd23: rise_tab = 8'd171;
      5'd24: rise_tab = 8'd169;
      5'd25: rise_tab = 8'd167;
      5'd26: rise_tab = 8'd165;
      5'd27: rise_tab = 8'd164;
      5'd28: rise_tab = 8'd162;
      5'd29: rise_tab = 8'd161;
      5'd30: rise_tab = 8'd160;
      5'd31: rise_tab = 8'd160;
      default: rise_tab = 8'd0;
    endcase
  endfunction

  // Place and start time of each appearance: 8 entries, one for each
  // 256-frame cycle. The values look random, and they need no registers.
  // {x (10 bits), start in steps of 16 frames (3 bits)}
  function [12:0] visit(input [2:0] n);
    case (n)
      3'd0: visit = {10'd300, 3'd1};
      3'd1: visit = {10'd90,  3'd4};
      3'd2: visit = {10'd470, 3'd2};
      3'd3: visit = {10'd180, 3'd6};
      3'd4: visit = {10'd540, 3'd0};
      3'd5: visit = {10'd60,  3'd3};
      3'd6: visit = {10'd390, 3'd5};
      default: visit = {10'd250, 3'd2};
    endcase
  endfunction

  wire [12:0] v       = visit(frame[10:8]);
  wire [9:0]  m_x     = v[12:3];           // left edge of the mascot
  wire [2:0]  m_start = v[2:0];

  // Timeline: rise 32 frames, hold 80 frames, sink 32 frames
  wire [7:0] t       = frame[7:0] - {1'b0, m_start, 4'd0};
  wire       started = (frame[7:0] >= {1'b0, m_start, 4'd0});
  wire       rising  = started && (t < 8'd32);
  wire       holding = started && (t >= 8'd32) && (t < 8'd112);
  wire       sinking = started && (t >= 8'd112) && (t < 8'd144);

  // Bob: a triangle wave of 0..3 pixels with a 32-frame period
  wire [3:0] bob_wave = frame[4] ? (4'd15 - frame[3:0]) : frame[3:0];
  wire [7:0] t_sink  = t - 8'd112;
  wire [7:0] lift    = rising  ? rise_tab(t[4:0]) :
                       holding ? 8'd160 + {6'd0, bob_wave[3:2]} :
                       sinking ? rise_tab(5'd31 - t_sink[4:0]) : 8'd0;  // rise, played backwards

  // Each logo pixel shows as a 2 x 2 block: 40 x 48 pixels on the screen
  wire [9:0] m_y     = 10'd480 - {2'd0, lift};
  wire [9:0] sx      = pix_x - m_x;
  wire [9:0] sy      = pix_y - m_y;
  wire [4:0] col     = sx[5:1];                          // 0..19 inside the box
  wire [4:0] mirror  = 5'd19 - col;

  // Stage 1: store the position inside the box
  reg       in_box;
  reg [4:0] row_r;                         // 0..23
  reg [3:0] mcol;                          // 0..9 (the logo is mirror-symmetric)
  always @(posedge clk) begin
    in_box <= (lift != 8'd0) && (sx < 10'd40) && (sy < 10'd48);
    row_r  <= sy[5:1];
    mcol   <= (col >= 5'd10) ? mirror[3:0] : col[3:0];
  end

  // Stage 2: ROM lookup
  wire [19:0] bits   = logo_row(row_r);
  wire [1:0]  px     = (mcol == 4'd0) ? bits[1:0]   :
                       (mcol == 4'd1) ? bits[3:2]   :
                       (mcol == 4'd2) ? bits[5:4]   :
                       (mcol == 4'd3) ? bits[7:6]   :
                       (mcol == 4'd4) ? bits[9:8]   :
                       (mcol == 4'd5) ? bits[11:10] :
                       (mcol == 4'd6) ? bits[13:12] :
                       (mcol == 4'd7) ? bits[15:14] :
                       (mcol == 4'd8) ? bits[17:16] : bits[19:18];

  // Visor glint: for 4 frames in every 32 while holding, cyan turns white
  wire       glint   = holding && (frame[4:2] == 3'd0);

  assign hit = in_box && (px != 2'd0);
  assign rgb = (px == 2'd1) ? 6'b00_00_00 :
               (px == 2'd2) ? 6'b11_11_11 :
               glint        ? 6'b11_11_11 : 6'b00_11_11;

endmodule
