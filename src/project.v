/*
 * Copyright (c) 2026 LHM
 * SPDX-License-Identifier: Apache-2.0
 *
 * Based on the VGA Playground "stripes" example,
 * Copyright (c) 2024 Uri Shaked, Apache-2.0.
 *
 * Starry VGA: night sky with a shooting star, twinkling stars, pulsing
 * sparkle stars, fireworks, and a city skyline made from the author's
 * GitHub contribution calendar for 2021 (the year the citrus repo started).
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
  reg [9:0] frame;
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) frame <= 10'd0;
    else        frame <= frame + 10'd1;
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

  // ---------- Fireworks: two launchers, 32 frames apart ----------
  wire       is_fw;
  wire [5:0] fw_rgb;

  starry_lhm_fireworks fireworks (
    .pix_x(pix_x), .pix_y(pix_y), .frame(frame),
    .hit(is_fw), .rgb(fw_rgb)
  );

  // ---------- Club mascot ----------
  wire       is_mascot;
  wire [5:0] mascot_rgb;

  starry_lhm_mascot mascot (
    .vsync(vsync), .rst_n(rst_n), .frame(frame),
    .pix_x(pix_x), .pix_y(pix_y),
    .hit(is_mascot), .rgb(mascot_rgb)
  );

  // ---------- Skyline: GitHub contributions in 2021 ----------
  // One building for each week (53 weeks). Each building is 11 pixels wide
  // with a 1-pixel gap, so the skyline is 636 pixels wide (x = 2 to 637).
  // The building height comes from the total contributions in that week.
  // The windows show the contribution level of each day in GitHub greens.

  // Week counter for the current pixel: no divider needed.
  reg [5:0] week;                          // 0..52 = building, 63 = left margin
  reg [3:0] wx;                            // 0..11 = pixel inside the week column
  always @(posedge clk) begin
    if (~rst_n || pix_x == 10'd799) begin
      week <= 6'd63;                       // x = 0, 1 are the left margin
      wx   <= 4'd10;
    end else if (wx == 4'd11) begin
      week <= week + 6'd1;
      wx   <= 4'd0;
    end else begin
      wx   <= wx + 4'd1;
    end
  end

  // ROM: building height in pixels for each week
  function [6:0] bldg_h(input [5:0] w);
    case (w)
      6'd0: bldg_h = 7'd6;
      6'd1: bldg_h = 7'd46;
      6'd2: bldg_h = 7'd32;
      6'd3: bldg_h = 7'd54;
      6'd4: bldg_h = 7'd49;
      6'd5: bldg_h = 7'd42;
      6'd6: bldg_h = 7'd64;
      6'd7: bldg_h = 7'd71;
      6'd8: bldg_h = 7'd83;
      6'd9: bldg_h = 7'd58;
      6'd10: bldg_h = 7'd77;
      6'd11: bldg_h = 7'd69;
      6'd12: bldg_h = 7'd71;
      6'd13: bldg_h = 7'd78;
      6'd14: bldg_h = 7'd96;
      6'd15: bldg_h = 7'd75;
      6'd16: bldg_h = 7'd19;
      6'd17: bldg_h = 7'd54;
      6'd18: bldg_h = 7'd84;
      6'd19: bldg_h = 7'd83;
      6'd20: bldg_h = 7'd63;
      6'd21: bldg_h = 7'd55;
      6'd22: bldg_h = 7'd64;
      6'd23: bldg_h = 7'd73;
      6'd24: bldg_h = 7'd70;
      6'd25: bldg_h = 7'd23;
      6'd26: bldg_h = 7'd19;
      6'd27: bldg_h = 7'd6;
      6'd28: bldg_h = 7'd26;
      6'd29: bldg_h = 7'd38;
      6'd30: bldg_h = 7'd64;
      6'd31: bldg_h = 7'd15;
      6'd32: bldg_h = 7'd6;
      6'd33: bldg_h = 7'd6;
      6'd34: bldg_h = 7'd37;
      6'd35: bldg_h = 7'd43;
      6'd36: bldg_h = 7'd49;
      6'd37: bldg_h = 7'd47;
      6'd38: bldg_h = 7'd34;
      6'd39: bldg_h = 7'd21;
      6'd40: bldg_h = 7'd33;
      6'd41: bldg_h = 7'd25;
      6'd42: bldg_h = 7'd6;
      6'd43: bldg_h = 7'd17;
      6'd44: bldg_h = 7'd25;
      6'd45: bldg_h = 7'd6;
      6'd46: bldg_h = 7'd21;
      6'd47: bldg_h = 7'd35;
      6'd48: bldg_h = 7'd27;
      6'd49: bldg_h = 7'd36;
      6'd50: bldg_h = 7'd35;
      6'd51: bldg_h = 7'd33;
      6'd52: bldg_h = 7'd38;
      default: bldg_h = 7'd0;
    endcase
  endfunction

  // ROM: contribution level (0..3) of each day. Bits [2d+1:2d] = day d (0 = Sunday).
  function [13:0] week_lv(input [5:0] w);
    case (w)
      6'd0: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd1: week_lv = 14'b00000100110100;  // Sat..Sun
      6'd2: week_lv = 14'b01010101000000;  // Sat..Sun
      6'd3: week_lv = 14'b00010101011110;  // Sat..Sun
      6'd4: week_lv = 14'b11000001010101;  // Sat..Sun
      6'd5: week_lv = 14'b00000001011001;  // Sat..Sun
      6'd6: week_lv = 14'b01110101001010;  // Sat..Sun
      6'd7: week_lv = 14'b10110101101001;  // Sat..Sun
      6'd8: week_lv = 14'b11011010011011;  // Sat..Sun
      6'd9: week_lv = 14'b01000101101001;  // Sat..Sun
      6'd10: week_lv = 14'b10011110111010;  // Sat..Sun
      6'd11: week_lv = 14'b00100101110110;  // Sat..Sun
      6'd12: week_lv = 14'b11010111100001;  // Sat..Sun
      6'd13: week_lv = 14'b01010111111001;  // Sat..Sun
      6'd14: week_lv = 14'b11110101100100;  // Sat..Sun
      6'd15: week_lv = 14'b00101001110111;  // Sat..Sun
      6'd16: week_lv = 14'b00010000000001;  // Sat..Sun
      6'd17: week_lv = 14'b10010110010000;  // Sat..Sun
      6'd18: week_lv = 14'b01101101101111;  // Sat..Sun
      6'd19: week_lv = 14'b10011011011011;  // Sat..Sun
      6'd20: week_lv = 14'b10001010001001;  // Sat..Sun
      6'd21: week_lv = 14'b00010110010110;  // Sat..Sun
      6'd22: week_lv = 14'b01011010100101;  // Sat..Sun
      6'd23: week_lv = 14'b01111011011001;  // Sat..Sun
      6'd24: week_lv = 14'b01100101101100;  // Sat..Sun
      6'd25: week_lv = 14'b00000101010000;  // Sat..Sun
      6'd26: week_lv = 14'b00000000000100;  // Sat..Sun
      6'd27: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd28: week_lv = 14'b00000001000000;  // Sat..Sun
      6'd29: week_lv = 14'b00001000010000;  // Sat..Sun
      6'd30: week_lv = 14'b01100010001101;  // Sat..Sun
      6'd31: week_lv = 14'b00000000000001;  // Sat..Sun
      6'd32: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd33: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd34: week_lv = 14'b10010000000000;  // Sat..Sun
      6'd35: week_lv = 14'b01010101010001;  // Sat..Sun
      6'd36: week_lv = 14'b11100000000000;  // Sat..Sun
      6'd37: week_lv = 14'b10010100010101;  // Sat..Sun
      6'd38: week_lv = 14'b00000101010101;  // Sat..Sun
      6'd39: week_lv = 14'b00000100000000;  // Sat..Sun
      6'd40: week_lv = 14'b00000000000110;  // Sat..Sun
      6'd41: week_lv = 14'b00000001010000;  // Sat..Sun
      6'd42: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd43: week_lv = 14'b00000000000001;  // Sat..Sun
      6'd44: week_lv = 14'b00000100000000;  // Sat..Sun
      6'd45: week_lv = 14'b00000000000000;  // Sat..Sun
      6'd46: week_lv = 14'b00000001000100;  // Sat..Sun
      6'd47: week_lv = 14'b01000000100001;  // Sat..Sun
      6'd48: week_lv = 14'b00000000000100;  // Sat..Sun
      6'd49: week_lv = 14'b01000000010101;  // Sat..Sun
      6'd50: week_lv = 14'b00010001000101;  // Sat..Sun
      6'd51: week_lv = 14'b01000100010101;  // Sat..Sun
      6'd52: week_lv = 14'b00010001010101;  // Sat..Sun
      default: week_lv = 14'd0;
    endcase
  endfunction

  wire       in_week  = (week <= 6'd52) && (wx <= 4'd10);
  wire [6:0] h        = bldg_h(week);
  wire [9:0] ry       = 10'd479 - pix_y;             // height above the bottom edge
  wire       is_bldg  = in_week && (ry < {3'd0, h});
  wire       is_roof  = is_bldg && (ry == {3'd0, h} - 10'd1);

  // Windows: one floor every 8 pixels. Each floor shows one day of the week.
  wire [3:0] floor_n  = ry[6:3];
  wire [3:0] floor_m7 = floor_n - 4'd7;
  wire [2:0] day      = (floor_n >= 4'd7) ? floor_m7[2:0] : floor_n[2:0];
  wire [13:0] lv_bits = week_lv(week);
  wire [1:0] day_lv   = lv_bits[{day, 1'b0} +: 2];
  wire       win_x    = (wx == 4'd2) || (wx == 4'd3) || (wx == 4'd7) || (wx == 4'd8);
  wire       win_y    = (ry[2:0] >= 3'd2) && (ry[2:0] <= 3'd4) && (ry + 10'd3 < {3'd0, h});
  wire       is_win   = is_bldg && win_x && win_y;

  // Building walls are slate blue, with a light roof edge.
  // GitHub greens: level 1 medium, level 3 bright. Unlit windows are dark.
  wire [5:0] win_rgb  = (day_lv == 2'd0) ? 6'b00_00_01 :
                        (day_lv == 2'd1) ? 6'b00_10_00 :
                        (day_lv == 2'd2) ? 6'b00_11_01 : 6'b10_11_10;
  wire [5:0] bldg_rgb = is_win  ? win_rgb :
                        is_roof ? 6'b10_10_11 : 6'b01_01_10;

  // ---------- Sky: solid colour bands, no dithering ----------
  //   y   0..415 : dark blue      (0,0,1)
  //   y 416..479 : horizon glow   (1,0,1)
  wire       horizon = (pix_y >= 10'd416);
  wire [5:0] sky_rgb = horizon ? 6'b01_00_01 : 6'b00_00_01;

  // ---------- Colour priority ----------
  // blanking -> skyline -> mascot -> meteor -> fireworks -> sparkle -> star -> sky
  wire [5:0] rgb = is_bldg     ? bldg_rgb :
                   is_mascot   ? mascot_rgb :
                   is_star     ? 6'b11_11_11 :
                   is_fw       ? fw_rgb :
                   is_rom_star ? {rom_level, rom_level, 2'b11} :
                   is_bg_star  ? 6'b11_11_11 : sky_rgb;

  assign R = video_active ? rgb[5:4] : 2'b00;
  assign G = video_active ? rgb[3:2] : 2'b00;
  assign B = video_active ? rgb[1:0] : 2'b00;

endmodule


// ---------- Fireworks ----------
// Two launchers, 32 frames apart. Each launcher repeats a 64-frame cycle:
// a rocket rises for 16 frames, the burst grows for 32 frames, and then
// the launcher waits for 16 frames. The two bursts never overlap, so both
// launchers share one burst unit. Each new launch uses the next position
// and colour from the tables.
module starry_lhm_fireworks(
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  input  wire [9:0] frame,
  output wire       hit,
  output wire [5:0] rgb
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

  // ROM: burst radius (fast at first, then slower)
  function [5:0] fw_r(input [4:0] t);
    case (t)
      5'd0: fw_r = 6'd0;
      5'd1: fw_r = 6'd4;
      5'd2: fw_r = 6'd8;
      5'd3: fw_r = 6'd11;
      5'd4: fw_r = 6'd15;
      5'd5: fw_r = 6'd18;
      5'd6: fw_r = 6'd22;
      5'd7: fw_r = 6'd25;
      5'd8: fw_r = 6'd28;
      5'd9: fw_r = 6'd31;
      5'd10: fw_r = 6'd34;
      5'd11: fw_r = 6'd36;
      5'd12: fw_r = 6'd39;
      5'd13: fw_r = 6'd41;
      5'd14: fw_r = 6'd43;
      5'd15: fw_r = 6'd45;
      5'd16: fw_r = 6'd47;
      5'd17: fw_r = 6'd49;
      5'd18: fw_r = 6'd51;
      5'd19: fw_r = 6'd53;
      5'd20: fw_r = 6'd54;
      5'd21: fw_r = 6'd56;
      5'd22: fw_r = 6'd57;
      5'd23: fw_r = 6'd58;
      5'd24: fw_r = 6'd59;
      5'd25: fw_r = 6'd60;
      5'd26: fw_r = 6'd60;
      5'd27: fw_r = 6'd61;
      5'd28: fw_r = 6'd61;
      5'd29: fw_r = 6'd62;
      5'd30: fw_r = 6'd62;
      5'd31: fw_r = 6'd62;
      default: fw_r = 6'd0;
    endcase
  endfunction

  // ROM: gravity droop of the burst centre
  function [3:0] fw_drop(input [4:0] t);
    case (t)
      5'd0: fw_drop = 4'd0;
      5'd1: fw_drop = 4'd0;
      5'd2: fw_drop = 4'd0;
      5'd3: fw_drop = 4'd0;
      5'd4: fw_drop = 4'd0;
      5'd5: fw_drop = 4'd0;
      5'd6: fw_drop = 4'd1;
      5'd7: fw_drop = 4'd1;
      5'd8: fw_drop = 4'd1;
      5'd9: fw_drop = 4'd1;
      5'd10: fw_drop = 4'd1;
      5'd11: fw_drop = 4'd2;
      5'd12: fw_drop = 4'd2;
      5'd13: fw_drop = 4'd2;
      5'd14: fw_drop = 4'd3;
      5'd15: fw_drop = 4'd3;
      5'd16: fw_drop = 4'd4;
      5'd17: fw_drop = 4'd4;
      5'd18: fw_drop = 4'd5;
      5'd19: fw_drop = 4'd5;
      5'd20: fw_drop = 4'd6;
      5'd21: fw_drop = 4'd6;
      5'd22: fw_drop = 4'd7;
      5'd23: fw_drop = 4'd8;
      5'd24: fw_drop = 4'd8;
      5'd25: fw_drop = 4'd9;
      5'd26: fw_drop = 4'd10;
      5'd27: fw_drop = 4'd11;
      5'd28: fw_drop = 4'd11;
      5'd29: fw_drop = 4'd12;
      5'd30: fw_drop = 4'd13;
      5'd31: fw_drop = 4'd14;
      default: fw_drop = 4'd0;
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

  // Add 1 to each 2-bit channel, stopping at 3 (a lighter, hotter colour)
  function [5:0] lighten(input [5:0] c);
    lighten = { (c[5:4] == 2'd3) ? 2'd3 : c[5:4] + 2'd1,
                (c[3:2] == 2'd3) ? 2'd3 : c[3:2] + 2'd1,
                (c[1:0] == 2'd3) ? 2'd3 : c[1:0] + 2'd1 };
  endfunction

  // ----- Launcher state -----
  wire [9:0]  f1     = frame + 10'd32;     // launcher 1 runs 32 frames later
  wire [5:0]  age0   = frame[5:0];
  wire [5:0]  age1   = f1[5:0];
  wire [3:0]  lnch0  = frame[9:6];
  wire [3:0]  lnch1  = f1[9:6];

  // ----- Rockets: one for each launcher -----
  // A rocket rises 8 pixels per frame and arrives at the burst centre at age 15.
  function rocket_px(input [9:0] px, input [9:0] py, input [5:0] age,
                     input [9:0] cx, input [9:0] cy, input trail);
    reg [9:0] ry;
    begin
      ry = cy + {3'd0, (4'd15 - age[3:0]), 3'd0} + 10'd8;
      rocket_px = (age < 6'd16) && (px >= cx) && (px <= cx + 10'd1) &&
                  (trail ? ((py >= ry + 10'd4) && (py < ry + 10'd14) && py[1])
                         : ((py >= ry) && (py < ry + 10'd4)));
    end
  endfunction

  wire [19:0] pos0 = fw_pos({1'b0, lnch0[2:0]});
  wire [19:0] pos1 = fw_pos({1'b1, lnch1[2:0]});

  wire rocket = rocket_px(pix_x, pix_y, age0, pos0[19:10], pos0[9:0], 1'b0) ||
                rocket_px(pix_x, pix_y, age1, pos1[19:10], pos1[9:0], 1'b0);
  wire trail  = rocket_px(pix_x, pix_y, age0, pos0[19:10], pos0[9:0], 1'b1) ||
                rocket_px(pix_x, pix_y, age1, pos1[19:10], pos1[9:0], 1'b1);

  // ----- Shared burst unit -----
  // Launcher 0 bursts at ages 16..47. At all other times, launcher 1 bursts.
  wire        sel   = !((age0 >= 6'd16) && (age0 < 6'd48));
  wire [5:0]  age   = sel ? age1 : age0;
  wire [19:0] pos   = sel ? pos1 : pos0;
  wire [2:0]  cidx  = sel ? (lnch1[2:0] + 3'd4) : lnch0[2:0];
  wire [9:0]  cx    = pos[19:10];
  wire [9:0]  cy    = pos[9:0];
  wire [5:0]  base  = fw_colour(cidx);

  wire [4:0]  t     = age[4:0] - 5'd16;    // 0..31 during the burst
  wire [5:0]  r     = fw_r(t);
  wire [9:0]  by    = cy + {6'd0, fw_drop(t)};

  // Distance from the burst centre. A burst is never larger than 62 pixels,
  // so 7 bits are sufficient when the pixel is near the centre.
  wire [9:0]  dx10  = (pix_x >= cx) ? pix_x - cx : cx - pix_x;
  wire [9:0]  dy10  = (pix_y >= by) ? pix_y - by : by - pix_y;
  wire        close = (dx10 < 10'd72) && (dy10 < 10'd72);
  wire [6:0]  dx    = dx10[6:0];
  wire [6:0]  dy    = dy10[6:0];

  // Distance |a - b| for 7-bit a and 6-bit b, saturated at 7
  function [2:0] absd(input [6:0] a, input [5:0] b);
    reg [7:0] d;
    begin
      d = {1'b0, a} - {2'b00, b};
      if (d[7]) d = -d;                    // absolute value
      absd = (d > 8'd7) ? 3'd7 : d[2:0];
    end
  endfunction

  // 1 when (ax, ay) is inside a diamond of radius 2 around (px, py).
  // Each spark is 13 pixels: larger and easier to see than a single pixel.
  function spark(input [6:0] ax, input [6:0] ay, input [5:0] px, input [5:0] py);
    reg [3:0] s;
    begin
      s = {1'b0, absd(ax, px)} + {1'b0, absd(ay, py)};
      spark = (s <= 4'd2);
    end
  endfunction

  // Spark directions in one quadrant: 0, 30, 45, 60 and 90 degrees.
  // cos 45 ~ r - r/4 - r/32, cos 30 ~ r - r/8, sin 30 = r/2.
  function ring(input [6:0] ax, input [6:0] ay, input [5:0] rr);
    reg [5:0] a, c, h;
    begin
      a = rr - (rr >> 2) - (rr >> 5);
      c = rr - (rr >> 3);
      h = rr >> 1;
      ring = spark(ax, ay, rr, 6'd0) || spark(ax, ay, 6'd0, rr) ||
             spark(ax, ay, a, a)     ||
             spark(ax, ay, c, h)     || spark(ax, ay, h, c);
    end
  endfunction

  wire [5:0] r_in  = r - (r >> 2);
  wire       outer = close && (r > 6'd3) && ring(dx, dy, r);
  wire       inner = close && (r > 6'd12) && ring(dx, dy, r_in);

  // White flash at the centre for the first 4 frames of the burst
  wire       flash = close && (t < 5'd4) && (dx < 7'd5 - {5'd0, t[1:0]}) &&
                     (dy < 7'd5 - {5'd0, t[1:0]});

  // The sparks keep full brightness. Near the end, they twinkle.
  wire       late    = (t >= 5'd20);
  wire       twinkle = !late || (pix_x[1] ^ pix_y[1] ^ frame[0]);

  assign hit = rocket || trail || flash || ((outer || inner) && twinkle);
  assign rgb = rocket ? 6'b11_11_10 :
               trail  ? 6'b11_10_00 :
               flash  ? 6'b11_11_11 :
               outer  ? base : lighten(base);

endmodule

// ---------- Club mascot ----------
// The mascot rises from behind the skyline at a random place and time,
// overshoots a little, bobs up and down, makes its visor glint, and then
// sinks back down. One appearance in each 256-frame cycle (about 4.3 s).
module starry_lhm_mascot(
  input  wire       vsync,
  input  wire       rst_n,
  input  wire [9:0] frame,
  input  wire [9:0] pix_x,
  input  wire [9:0] pix_y,
  output wire       hit,
  output wire [5:0] rgb
);

  // 20 x 24 pixel art, 2 bits per pixel. Column 0 is bits [1:0].
  // 0 = transparent, 1 = outline, 2 = white, 3 = cyan
  function [39:0] logo_row(input [4:0] r);
    case (r)
      5'd0: logo_row = 40'h00003C0000;  // .........cc.........
      5'd1: logo_row = 40'h000A3CA000;  // ......ww.cc.ww......
      5'd2: logo_row = 40'h00A0000A00;  // ....ww........ww....
      5'd3: logo_row = 40'h0200550080;  // ...w....kkkk....w...
      5'd4: logo_row = 40'h0805AA5020;  // ..w...kkwwwwkk...w..
      5'd5: logo_row = 40'h081AAAA420;  // ..w..kwwwwwwwwk..w..
      5'd6: logo_row = 40'h0855555520;  // ..w.kkkkkkkkkkkk.w..
      5'd7: logo_row = 40'h207FFFBD08;  // .w..kccwccccccck..w.
      5'd8: logo_row = 40'h21FFFFED08;  // .w..kcwccccccccck.w.
      5'd9: logo_row = 40'h2055555508;  // .w..kkkkkkkkkkkk..w.
      5'd10: logo_row = 40'h741AAAA41D;  // kck..kwwwwwwwwk..kck
      5'd11: logo_row = 40'h641A69A419;  // kwk..kwwkwwkwwk..kwk
      5'd12: logo_row = 40'h191A96A464;  // .kwk.kwwwkkwwwk.kwk.
      5'd13: logo_row = 40'h0645AA5190;  // ..kwk.kkwwwwkk.kwk..
      5'd14: logo_row = 40'h0191554640;  // ...kwk.kkkkkk.kwk...
      5'd15: logo_row = 40'h0066AA9900;  // ....kwkwwwwwwkwk....
      5'd16: logo_row = 40'h001AAAA400;  // .....kwwwwwwwwk.....
      5'd17: logo_row = 40'h0006AA9000;  // ......kwwwwwwk......
      5'd18: logo_row = 40'h0006AA9000;  // ......kwwwwwwk......
      5'd19: logo_row = 40'h0006AA9000;  // ......kwwwwwwk......
      5'd20: logo_row = 40'h0001AA4000;  // .......kwwwwk.......
      5'd21: logo_row = 40'h0001964000;  // .......kwkkwk.......
      5'd22: logo_row = 40'h0001964000;  // .......kwkkwk.......
      5'd23: logo_row = 40'h0001414000;  // .......kk..kk.......
      default: logo_row = 40'h0;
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

  // Sink: ease-in from 160 pixels back to 0
  function [7:0] sink_tab(input [4:0] t);
    case (t)
      5'd0: sink_tab = 8'd160;
      5'd1: sink_tab = 8'd160;
      5'd2: sink_tab = 8'd159;
      5'd3: sink_tab = 8'd159;
      5'd4: sink_tab = 8'd157;
      5'd5: sink_tab = 8'd156;
      5'd6: sink_tab = 8'd154;
      5'd7: sink_tab = 8'd152;
      5'd8: sink_tab = 8'd149;
      5'd9: sink_tab = 8'd147;
      5'd10: sink_tab = 8'd143;
      5'd11: sink_tab = 8'd140;
      5'd12: sink_tab = 8'd136;
      5'd13: sink_tab = 8'd132;
      5'd14: sink_tab = 8'd127;
      5'd15: sink_tab = 8'd123;
      5'd16: sink_tab = 8'd117;
      5'd17: sink_tab = 8'd112;
      5'd18: sink_tab = 8'd106;
      5'd19: sink_tab = 8'd100;
      5'd20: sink_tab = 8'd93;
      5'd21: sink_tab = 8'd87;
      5'd22: sink_tab = 8'd79;
      5'd23: sink_tab = 8'd72;
      5'd24: sink_tab = 8'd64;
      5'd25: sink_tab = 8'd56;
      5'd26: sink_tab = 8'd47;
      5'd27: sink_tab = 8'd39;
      5'd28: sink_tab = 8'd29;
      5'd29: sink_tab = 8'd20;
      5'd30: sink_tab = 8'd10;
      5'd31: sink_tab = 8'd0;
      default: sink_tab = 8'd0;
    endcase
  endfunction

  // Random numbers: 16-bit LFSR, one step per frame
  reg [15:0] lfsr;
  reg [9:0]  m_x;      // left edge of the mascot for this cycle
  reg [2:0]  m_start;  // start time in this cycle, in steps of 16 frames
  always @(posedge vsync, negedge rst_n) begin
    if (~rst_n) begin
      lfsr    <= 16'hBEEF;
      m_x     <= 10'd300;
      m_start <= 3'd0;
    end else begin
      lfsr <= {lfsr[14:0], lfsr[15] ^ lfsr[13] ^ lfsr[12] ^ lfsr[10]};
      if (frame[7:0] == 8'd255) begin      // choose the next appearance
        m_x     <= 10'd40 + {1'b0, lfsr[8:0]};   // x = 40..551
        m_start <= lfsr[11:9];                    // start = 0..112 frames
      end
    end
  end

  // Timeline: rise 32 frames, hold 80 frames, sink 32 frames
  wire [7:0] t       = frame[7:0] - {1'b0, m_start, 4'd0};
  wire       started = (frame[7:0] >= {1'b0, m_start, 4'd0});
  wire       rising  = started && (t < 8'd32);
  wire       holding = started && (t >= 8'd32) && (t < 8'd112);
  wire       sinking = started && (t >= 8'd112) && (t < 8'd144);

  // Bob: a triangle wave of 0..3 pixels with a 32-frame period
  wire [3:0] bob_wave     = frame[4] ? (4'd15 - frame[3:0]) : frame[3:0];
  wire [7:0] t_sink  = t - 8'd112;
  wire [7:0] lift    = rising  ? rise_tab(t[4:0]) :
                       holding ? 8'd160 + {6'd0, bob_wave[3:2]} :
                       sinking ? sink_tab(t_sink[4:0]) : 8'd0;

  // Each logo pixel shows as a 2 x 2 block: 40 x 48 pixels on the screen
  wire [9:0] m_y     = 10'd480 - {2'd0, lift};
  wire [9:0] sx      = pix_x - m_x;
  wire [9:0] sy      = pix_y - m_y;
  wire       in_box  = (lift != 8'd0) && (sx < 10'd40) && (sy < 10'd48);
  wire [39:0] bits   = logo_row(sy[5:1]);
  wire [1:0] px      = bits[{sx[5:1], 1'b0} +: 2];

  // Visor glint: for 4 frames in every 32 while holding, cyan turns white
  wire       glint   = holding && (frame[4:2] == 3'd0);

  assign hit = in_box && (px != 2'd0);
  assign rgb = (px == 2'd1) ? 6'b00_00_00 :
               (px == 2'd2) ? 6'b11_11_11 :
               glint        ? 6'b11_11_11 : 6'b00_11_11;

endmodule
