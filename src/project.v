/*
 * Copyright (c) 2024 Uri Shaked
 * SPDX-License-Identifier: Apache-2.0
 */

`default_nettype none

module tt_um_vga_example(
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
  // ---------- Step 1: fixed star ----------
  reg [9:0] STAR_X    = 10'd200;  // left edge of the star
  reg [9:0] STAR_Y    = 10'd120;  // top edge of the star
  reg [9:0] STAR_SIZE = 10'd4;    // 4 x 4 pixels

  // 1 when the current pixel is inside the star box
  wire is_star = (pix_x >= STAR_X) && (pix_x < STAR_X + STAR_SIZE) &&
                 (pix_y >= STAR_Y) && (pix_y < STAR_Y + STAR_SIZE);

  // Colour priority: blanking -> star -> sky
  assign R = !video_active ? 2'b00 : is_star ? 2'b11 : 2'b00;
  assign G = !video_active ? 2'b00 : is_star ? 2'b11 : 2'b00;
  assign B = !video_active ? 2'b00 : is_star ? 2'b11 :
             (pix_y[8] ? 2'b10 : 2'b01);
  
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) begin
      STAR_X <= 10'd000;
      STAR_Y <= 10'd240;
    end
    else begin
      STAR_X <= STAR_X + 6;
      STAR_Y <= STAR_Y - 1;
    end    
  end

  // ---------- Step 3: background stars ----------
  // 20-bit LFSR: advances once per pixel clock.
  // It restarts with the same seed at the start of each frame,
  // so the stars stay in the same places.
  reg [19:0] sky_lfsr;
  reg [19:0] line_start;   // LFSR value at the start of an even line
  wire [19:0] lfsr_next = {sky_lfsr[18:0], sky_lfsr[19] ^ sky_lfsr[16]};
  always @(posedge clk) begin
    if (~rst_n || (pix_x == 0 && pix_y == 0)) begin
      sky_lfsr   <= 20'hACE1F;          // seed: any value except 0
      line_start <= 20'hACE1F;
    end else if (pix_x == 0) begin
      if (pix_y[0]) sky_lfsr   <= line_start;  // odd line: replay the even line
      else          line_start <= sky_lfsr;    // even line: remember its start
    end else if (pix_x[0]) begin
      sky_lfsr <= lfsr_next;                    // advance every 2nd pixel
    end
  end

  // Bits 7:0 all 1 and bit 8 = 0: about 1 block in 512.
  // Each star is a 2 x 2 pixel block.
  wire is_bg_star = (sky_lfsr[8:0] == 9'b0_1111_1111);

  // Bits 8:0 all 1 and bit 9 = 0: about 1 pixel in 1024.
  // Bit 9 = 0 prevents two star pixels side by side.
  wire       is_bg_star = (sky_lfsr[9:0] == 10'b01_1111_1111);

  // ---------- Step 4: big twinkling stars from a small ROM ----------
  // Frame counter: +1 at each frame (about 60 per second)
  reg [7:0] frame;
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) frame <= 8'd0;
    else        frame <= frame + 8'd1;
  end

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

  // The screen is a grid of 8x8 cells: 80 columns x 60 rows
  wire [6:0] cell_x = pix_x[9:3];
  wire [6:0] cell_y = pix_y[9:3];
  wire [2:0] col    = pix_x[2:0];
  wire [2:0] row    = pix_y[2:0];

  // Four big stars at fixed cells. Each star has its own phase.
  wire hit0 = (cell_x == 7'd10) && (cell_y == 7'd6);
  wire hit1 = (cell_x == 7'd52) && (cell_y == 7'd10);
  wire hit2 = (cell_x == 7'd31) && (cell_y == 7'd22);
  wire hit3 = (cell_x == 7'd68) && (cell_y == 7'd41);
  wire in_star_cell = hit0 | hit1 | hit2 | hit3;
  wire [1:0] phase  = hit1 ? 2'd1 : hit2 ? 2'd2 : hit3 ? 2'd3 : 2'd0;

  // Read the ROMs for this pixel
  wire [7:0] s_row   = shape_row(row);
  wire [7:0] c_row   = core_row(row);
  wire       on_shape = s_row[3'd7 - col];
  wire       on_core  = c_row[3'd7 - col];

  // Gentle pulse: the level changes every 32 frames (about 0.5 s)
  // Sequence: 1, 2, 3, 2, 1, 2, 3, 2, ...
  wire [1:0] step  = frame[6:5] + phase;
  wire [1:0] level = (step == 2'd0) ? 2'd1 :
                     (step == 2'd1) ? 2'd2 :
                     (step == 2'd2) ? 2'd3 : 2'd2;

  // The arms are one level dimmer than the core.
  // At the dimmest step, the arms go out and only the core shows.
  wire [1:0] rom_level   = on_core ? level : level - 2'd1;
  wire       is_rom_star = in_star_cell && on_shape && (rom_level != 2'd0);

  // Background stars twinkle too: each star is bright for 1/4 of the time,
  // and the bright quarter is different for each star.
  wire [1:0] bg_twinkle = (frame[7:6] == sky_lfsr[13:12]) ? 2'b11 : 2'b10;

  // Darker sky: black with dithered dark blue at the top, dark blue at the bottom
  wire       dither  = pix_x[0] ^ pix_y[0];             // checkerboard
  wire [1:0] sky_b   = pix_y[8] ? 2'b01 : (dither ? 2'b01 : 2'b00);

  // Colour priority: blanking -> meteor -> ROM star -> background star -> sky
  assign R = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? rom_level :
             is_bg_star ? bg_twinkle : 2'b00;
  assign G = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? rom_level :
             is_bg_star ? bg_twinkle : 2'b00;
  assign B = !video_active ? 2'b00 : is_star ? 2'b11 : is_rom_star ? 2'b11 :
             is_bg_star ? 2'b11 : sky_b;
             
endmodule
