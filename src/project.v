/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 *
 * Night sky with a shooting star, twinkling stars and pulsing sparkle stars.
 */

`default_nettype none

module tt_um_vga_starry_night_lhm(
  input  wire [7:0] ui_in,    // Dedicated inputs
  output wire [7:0] uo_out,   // Dedicated outputs
  input  wire [7:0] uio_in,   // IOs: Input path
  output wire [7:0] uio_out,  // IOs: Output path
  output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
  input  wire       ena,      // always 1 when the design is powered, so you can ignore it
  input  wire       clk,      // clock
  input  wire       rst_n     // reset_n - low to reset
);

  // VGA signals
  wire hsync;
  wire vsync;
  wire [1:0] R;
  wire [1:0] G;
  wire [1:0] B;
  wire video_active;
  wire [9:0] pix_x;
  wire [9:0] pix_y;

  // TinyVGA PMOD
  assign uo_out = {hsync, B[0], G[0], R[0], vsync, B[1], G[1], R[1]};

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

  // ---------- Frame counter: +1 at each frame (about 60 per second) ----------
  reg [7:0] frame;
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) frame <= 8'd0;
    else        frame <= frame + 8'd1;
  end

  // ---------- Shooting star (meteor) ----------
  localparam [9:0] STAR_SIZE = 10'd6;      // 6 x 6 pixels
  localparam [9:0] START_X   = 10'd0;
  localparam [9:0] START_Y   = 10'd240;

  reg [9:0] star_x;                        // left edge of the meteor
  reg [9:0] star_y;                        // top edge of the meteor

  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) begin
      star_x <= START_X;
      star_y <= START_Y;
    end else if (star_x > 10'd639 || star_y > 10'd479) begin
      // Off the screen: start again. When star_y goes below 0,
      // it wraps to a large number, so this check also catches the top edge.
      star_x <= START_X;
      star_y <= START_Y;
    end else begin
      star_x <= star_x + 10'd6;
      star_y <= star_y - 10'd1;
    end
  end

  wire is_star = (pix_x >= star_x) && (pix_x < star_x + STAR_SIZE) &&
                 (pix_y >= star_y) && (pix_y < star_y + STAR_SIZE);

  // ---------- Background stars: 2 x 2 pixel blocks ----------
  // A 20-bit LFSR advances on every 2nd pixel. Each odd line replays the
  // line above it. The LFSR restarts with the same seed at each frame,
  // so the stars stay in the same places.
  reg  [19:0] sky_lfsr;
  reg  [19:0] line_start;                  // LFSR value at the start of an even line
  wire [19:0] lfsr_next = {sky_lfsr[18:0], sky_lfsr[19] ^ sky_lfsr[16]};

  always @(posedge clk) begin
    if (~rst_n || (pix_x == 0 && pix_y == 0)) begin
      sky_lfsr   <= 20'hACE1F;             // seed: any value except 0
      line_start <= 20'hACE1F;
    end else if (pix_x == 0) begin
      if (pix_y[0]) sky_lfsr   <= line_start;   // odd line: replay the even line
      else          line_start <= sky_lfsr;     // even line: remember its start
    end else if (pix_x[0]) begin
      sky_lfsr <= lfsr_next;                    // advance every 2nd pixel
    end
  end

  // Bits 5:0 all 1 and bit 6 = 0: about 1 block in 128.
  wire is_bg_star = (sky_lfsr[6:0] == 7'b011_1111);

  // All background stars are full white for the best contrast.
  wire [1:0] bg_rg     = 2'b11;

  // ---------- Sparkle stars from a small ROM ----------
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
  wire hit4 = (cell_x == 6'd9)  && (cell_y == 6'd21);
  wire in_star_cell = hit0 | hit1 | hit2 | hit3 | hit4;
  wire [1:0] phase  = hit1 ? 2'd1 : hit2 ? 2'd2 : hit3 ? 2'd3 : hit4 ? 2'd1 : 2'd0;

  // Read the ROMs for this pixel
  wire [7:0] s_row    = shape_row(row);
  wire [7:0] c_row    = core_row(row);
  wire       on_shape = s_row[3'd7 - col];
  wire       on_core  = c_row[3'd7 - col];

  // Gentle pulse of the arms: level 1, 2, 3, 2, ... every 32 frames (about 0.5 s).
  // The core is always at full brightness, so each sparkle is always easy to see.
  wire [1:0] step      = frame[6:5] + phase;
  wire [1:0] arm_level = (step == 2'd0) ? 2'd1 :
                         (step == 2'd1) ? 2'd2 :
                         (step == 2'd2) ? 2'd3 : 2'd2;
  wire [1:0] rom_level   = on_core ? 2'd3 : arm_level;
  wire       is_rom_star = in_star_cell && on_shape;

  // ---------- Sky: solid colour bands, no dithering ----------
  // Solid colours look stable on LCD monitors. A sky that is not black also
  // helps the monitor's auto-adjust find the edges of the picture.
  //   y   0..415 : dark blue      (0,0,1)
  //   y 416..479 : horizon glow   (1,0,1)
  wire       horizon = (pix_y >= 10'd416);
  wire [1:0] sky_r   = horizon  ? 2'b01 : 2'b00;
  wire [1:0] sky_g   = 2'b00;
  wire [1:0] sky_b   = 2'b01;

  // ---------- Colour priority: blanking -> meteor -> sparkle -> star -> sky ----------
  assign R = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? rom_level :
             is_bg_star ? bg_rg : sky_r;
  assign G = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? rom_level :
             is_bg_star ? bg_rg : sky_g;
  assign B = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? 2'b11 :
             is_bg_star ? 2'b11 : sky_b;

endmodule
