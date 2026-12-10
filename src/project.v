/*
 * Floating bubble for the Tiny Tapeout VGA Playground
 * SPDX-License-Identifier: Apache-2.0
 *
 * Paste this whole file into the editor at https://vga-playground.com/
 * (it replaces the preset code; hvsync_generator is already provided there).
 *
 * A translucent bubble drifts around the screen, bounces off the edges and
 * gently bobs up and down. No multipliers are used (the "circle" is an
 * octagon built from add/compare/shift), so it stays small enough for a tile.
 */

`default_nettype none

module tt_um_vga_example (
    input  wire [7:0] ui_in,    // Dedicated inputs
    output wire [7:0] uo_out,   // Dedicated outputs
    input  wire [7:0] uio_in,   // IOs: Input path
    output wire [7:0] uio_out,  // IOs: Output path
    output wire [7:0] uio_oe,   // IOs: Enable path (active high: 0=input, 1=output)
    input  wire       ena,      // always 1 when the design is powered
    input  wire       clk,      // clock (25.175 MHz -> one pixel per clock)
    input  wire       rst_n     // reset_n - low to reset
);

  // ---------------------------------------------------------------- VGA ---
  wire hsync, vsync, video_active;
  wire [9:0] pix_x, pix_y;

  hvsync_generator hvsync_gen (
      .clk(clk),
      .reset(~rst_n),
      .hsync(hsync),
      .vsync(vsync),
      .display_on(video_active),
      .hpos(pix_x),
      .vpos(pix_y)
  );

  // ------------------------------------------------------- bubble state ---
  localparam [9:0] R      = 10'd32;  // bubble "radius" in pixels
  localparam [9:0] R_IN   = 10'd29;  // inner edge of the rim (rim is 3px thick)
  localparam [9:0] X_MIN  = 10'd40;
  localparam [9:0] X_MAX  = 10'd600;
  localparam [9:0] Y_MIN  = 10'd48;  // leaves room for the bobbing offset
  localparam [9:0] Y_MAX  = 10'd424;

  reg [9:0] cx, cy;       // base centre of the bubble
  reg       dir_x, dir_y; // 1 = moving right / down
  reg [8:0] frame;        // frame counter, drives the bobbing

  // one tick per frame: when the beam is at the top-left pixel
  wire frame_tick = (pix_x == 10'd0) && (pix_y == 10'd0);

  // bobbing: triangle wave 0..7 px, period 128 frames (~2 s)
  wire [5:0] tri_raw = frame[6] ? ~frame[5:0] : frame[5:0];
  wire [9:0] bob     = {7'd0, tri_raw[5:3]};

  always @(posedge clk) begin
    if (~rst_n) begin
      cx    <= 10'd120;
      cy    <= 10'd160;
      dir_x <= 1'b1;
      dir_y <= 1'b1;
      frame <= 9'd0;
    end else if (frame_tick) begin
      frame <= frame + 9'd1;

      // horizontal: 1 px every frame
      cx <= dir_x ? cx + 10'd1 : cx - 10'd1;
      if (cx >= X_MAX) dir_x <= 1'b0;
      if (cx <= X_MIN) dir_x <= 1'b1;

      // vertical: 1 px every other frame (gives a shallower, floatier path)
      if (frame[0]) begin
        cy <= dir_y ? cy + 10'd1 : cy - 10'd1;
        if (cy >= Y_MAX) dir_y <= 1'b0;
        if (cy <= Y_MIN) dir_y <= 1'b1;
      end
    end
  end

  wire [9:0] by = cy + bob;  // where the bubble is actually drawn

  // ------------------------------------------------ octagon distance test --
  // Signed distance from the bubble centre, then absolute value.
  wire signed [10:0] dx = $signed({1'b0, pix_x}) - $signed({1'b0, cx});
  wire signed [10:0] dy = $signed({1'b0, pix_y}) - $signed({1'b0, by});
  wire [9:0] ax = dx[10] ? -dx[9:0] : dx[9:0];
  wire [9:0] ay = dy[10] ? -dy[9:0] : dy[9:0];

  // octagon with half-width r: |x|<r, |y|<r, |x|+|y| < ~1.375 r
  function inside_oct(input [9:0] a, input [9:0] b, input [9:0] r);
    reg [9:0] lim;
    begin
      lim        = r + (r >> 1) - (r >> 3);
      inside_oct = (a < r) && (b < r) && ((a + b) < lim);
    end
  endfunction

  wire in_outer = inside_oct(ax, ay, R);
  wire in_inner = inside_oct(ax, ay, R_IN);
  wire rim      = in_outer & ~in_inner;

  // small shiny highlight, up and to the left of centre
  wire signed [10:0] hx = dx + 11'sd12;
  wire signed [10:0] hy = dy + 11'sd12;
  wire [9:0] hax = hx[10] ? -hx[9:0] : hx[9:0];
  wire [9:0] hay = hy[10] ? -hy[9:0] : hy[9:0];
  wire highlight = inside_oct(hax, hay, 10'd5) & in_inner;

  // --------------------------------------------------------------- colour --
  // background: deep blue at the top fading to cyan at the bottom
  wire [1:0] bg_r = 2'b00;
  wire [1:0] bg_g = pix_y[8:7];
  wire [1:0] bg_b = 2'b11;

  reg [1:0] R_out, G_out, B_out;
  always @(*) begin
    if (~video_active) begin
      {R_out, G_out, B_out} = 6'b000000;
    end else if (rim | highlight) begin
      {R_out, G_out, B_out} = 6'b111111;                       // white
    end else if (in_inner) begin
      {R_out, G_out, B_out} = {bg_r | 2'b01, bg_g | 2'b01, bg_b};  // lighter body
    end else begin
      {R_out, G_out, B_out} = {bg_r, bg_g, bg_b};
    end
  end

  // Tiny VGA PMOD pinout: {hsync, B0, G0, R0, vsync, B1, G1, R1}
  assign uo_out  = {hsync, B_out[0], G_out[0], R_out[0], vsync, B_out[1], G_out[1], R_out[1]};
  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  // avoid unused-signal warnings
  wire _unused = &{ena, ui_in, uio_in, 1'b0};

endmodule