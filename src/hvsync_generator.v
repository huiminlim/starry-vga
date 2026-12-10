`ifndef HVSYNC_GENERATOR_H
`define HVSYNC_GENERATOR_H

/*
Video sync generator, used to drive a VGA monitor.
Timing from: https://en.wikipedia.org/wiki/Video_Graphics_Array
To use:
- Wire the hsync and vsync signals to top level outputs
- Add a 3-bit (or more) "rgb" output to the top level

This file comes from the VGA Playground project template
(https://vga-playground.com). Starry VGA changes one thing: the reset of
the two counters is asynchronous (see the comment above the counters).

Signals:
- clk         Pixel clock. 25.175 MHz gives 640 x 480 at 60 Hz.
- reset       Reset, active high, asynchronous.
- hsync       Horizontal sync, active low. Low for hpos = 656..751.
- vsync       Vertical sync, active low. Low for vpos = 490..491.
- display_on  1 in the visible area (hpos < 640 and vpos < 480).
- hpos        Horizontal position of the pixel, 0..799.
- vpos        Vertical position of the pixel (line), 0..524.

hsync and vsync are registers. Thus each sync output changes 1 clock after
hpos or vpos gets to the values above.
*/

module hvsync_generator(clk, reset, hsync, vsync, display_on, hpos, vpos);

  input clk;
  input reset;
  output reg hsync, vsync;
  output display_on;
  output reg [9:0] hpos;
  output reg [9:0] vpos;

  // declarations for TV-simulator sync parameters
  // horizontal constants
  parameter H_DISPLAY       = 640; // horizontal display width
  parameter H_BACK          =  48; // horizontal left border (back porch)
  parameter H_FRONT         =  16; // horizontal right border (front porch)
  parameter H_SYNC          =  96; // horizontal sync width
  // vertical constants
  parameter V_DISPLAY       = 480; // vertical display height
  parameter V_TOP           =  33; // vertical top border
  parameter V_BOTTOM        =  10; // vertical bottom border
  parameter V_SYNC          =   2; // vertical sync # lines
  // derived constants
  parameter H_SYNC_START    = H_DISPLAY + H_FRONT;
  parameter H_SYNC_END      = H_DISPLAY + H_FRONT + H_SYNC - 1;
  parameter H_MAX           = H_DISPLAY + H_BACK + H_FRONT + H_SYNC - 1;
  parameter V_SYNC_START    = V_DISPLAY + V_BOTTOM;
  parameter V_SYNC_END      = V_DISPLAY + V_BOTTOM + V_SYNC - 1;
  parameter V_MAX           = V_DISPLAY + V_TOP + V_BOTTOM + V_SYNC - 1;

  wire hmaxxed = (hpos == H_MAX);  // set when hpos is maximum
  wire vmaxxed = (vpos == V_MAX);  // set when vpos is maximum

  // The reset is asynchronous. Then all four registers have a known value
  // during reset in all simulations, also in the gate-level simulation,
  // where a synchronous reset through a multiplexer cell can stay unknown (X).

  // horizontal position counter
  always @(posedge clk or posedge reset)
  begin
    if (reset) begin
      hsync <= 1'b1;
      hpos  <= 0;
    end else begin
      hsync <= ~(hpos>=H_SYNC_START && hpos<=H_SYNC_END);
      if(hmaxxed)
        hpos <= 0;
      else
        hpos <= hpos + 1;
    end
  end

  // vertical position counter
  always @(posedge clk or posedge reset)
  begin
    if (reset) begin
      vsync <= 1'b1;
      vpos  <= 0;
    end else begin
      vsync <= ~(vpos>=V_SYNC_START && vpos<=V_SYNC_END);
      if(hmaxxed) begin
        if (vmaxxed)
          vpos <= 0;
        else
          vpos <= vpos + 1;
      end
    end
  end

  // display_on is set when beam is in "safe" visible frame
  assign display_on = (hpos<H_DISPLAY) && (vpos<V_DISPLAY);

endmodule

`endif
