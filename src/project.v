/*
 * Floating bubble for the Tiny Tapeout VGA Playground
 * SPDX-License-Identifier: Apache-2.0
 *
 * A translucent bubble drifts around the screen, bounces off the edges and
 * gently bobs up and down. No multipliers are used (the "circle" is an
 * octagon built from add/compare), and the per-pixel work is split into a
 * 4-stage pipeline so every register-to-register path is short enough to
 * meet timing at 25.175 MHz on the slower ASIC process.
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

  // ---------------------------------------------------------- constants ---
  localparam [9:0] X_MIN = 10'd40;
  localparam [9:0] X_MAX = 10'd600;
  localparam [9:0] Y_MIN = 10'd48;   // leaves room for the bobbing offset
  localparam [9:0] Y_MAX = 10'd424;

  // octagon "radii" (half-widths) and their diagonal limits (~1.375 * r)
  localparam [6:0] R_OUT  = 7'd32;   // outer edge of the bubble
  localparam [6:0] R_IN   = 7'd29;   // inner edge of the rim (3px rim)
  localparam [6:0] R_HL   = 7'd5;    // highlight size
  localparam [7:0] LIM_OUT = 8'd44;  // 32 + 16 - 4
  localparam [7:0] LIM_IN  = 8'd40;  // 29 + 14 - 3
  localparam [7:0] LIM_HL  = 8'd7;   //  5 +  2 - 0

  // ------------------------------------------------------- bubble state ---
  reg [9:0] cx, cy;       // base centre of the bubble
  reg       dir_x, dir_y; // 1 = moving right / down
  reg [6:0] frame;        // frame counter, drives the bobbing

  // one tick per frame: when the beam is at the top-left pixel
  wire frame_tick = (pix_x == 10'd0) && (pix_y == 10'd0);

  // bobbing: triangle wave 0..7 px, period 128 frames (~2 s)
  wire [2:0] bob = frame[6] ? ~frame[5:3] : frame[5:3];

  always @(posedge clk) begin
    if (~rst_n) begin
      cx    <= 10'd120;
      cy    <= 10'd160;
      dir_x <= 1'b1;
      dir_y <= 1'b1;
      frame <= 7'd0;
    end else if (frame_tick) begin
      frame <= frame + 7'd1;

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

  // where the bubble is drawn vertically (registered to keep the path short)
  reg [9:0] by;
  always @(posedge clk) by <= cy + {7'd0, bob};

  // ============================================================ PIPELINE ===
  // Stage 1: distance from the bubble centre (10-bit subtract).
  //          Keep only 7 signed bits; "near" says the value really fits.
  wire [9:0] dx_full = pix_x - cx;
  wire [9:0] dy_full = pix_y - by;

  reg [6:0] dx1, dy1;
  reg       near_x1, near_y1;
  reg       vid1, hs1, vs1;
  reg [1:0] gy1;

  always @(posedge clk) begin
    dx1     <= dx_full[6:0];
    dy1     <= dy_full[6:0];
    near_x1 <= (dx_full[9:6] == 4'b0000) | (dx_full[9:6] == 4'b1111);
    near_y1 <= (dy_full[9:6] == 4'b0000) | (dy_full[9:6] == 4'b1111);
    vid1    <= video_active;
    hs1     <= hsync;
    vs1     <= vsync;
    gy1     <= pix_y[8:7];
  end

  // Stage 2: absolute values, and the offset distances for the highlight.
  reg [6:0] ax2, ay2;
  reg [7:0] hx2, hy2;
  reg       near2;
  reg       vid2, hs2, vs2;
  reg [1:0] gy2;

  always @(posedge clk) begin
    ax2   <= dx1[6] ? (~dx1 + 7'd1) : dx1;
    ay2   <= dy1[6] ? (~dy1 + 7'd1) : dy1;
    hx2   <= {dx1[6], dx1} + 8'd12;   // highlight sits up-left of centre
    hy2   <= {dy1[6], dy1} + 8'd12;
    near2 <= near_x1 & near_y1;
    vid2  <= vid1;
    hs2   <= hs1;
    vs2   <= vs1;
    gy2   <= gy1;
  end

  // Stage 3: octagon tests for the bubble, absolute values for the highlight.
  wire [7:0] sum3   = {1'b0, ax2} + {1'b0, ay2};
  wire       outer3 = near2 & (ax2 < R_OUT) & (ay2 < R_OUT) & (sum3 < LIM_OUT);
  wire       inner3 = near2 & (ax2 < R_IN)  & (ay2 < R_IN)  & (sum3 < LIM_IN);
  wire [6:0] habs_x = hx2[7] ? (~hx2[6:0] + 7'd1) : hx2[6:0];
  wire [6:0] habs_y = hy2[7] ? (~hy2[6:0] + 7'd1) : hy2[6:0];

  reg       outer3_r, inner3_r;
  reg [6:0] hax3, hay3;
  reg       vid3, hs3, vs3;
  reg [1:0] gy3;

  always @(posedge clk) begin
    outer3_r <= outer3;
    inner3_r <= inner3;
    hax3     <= habs_x;
    hay3     <= habs_y;
    vid3     <= vid2;
    hs3      <= hs2;
    vs3      <= vs2;
    gy3      <= gy2;
  end

  // Stage 4: highlight test + colour, registered straight to the outputs.
  wire [7:0] hsum = {1'b0, hax3} + {1'b0, hay3};
  wire       hl   = (hax3 < R_HL) & (hay3 < R_HL) & (hsum < LIM_HL);

  reg [1:0] r4, g4, b4;
  reg       hs4, vs4;

  always @(posedge clk) begin
    hs4 <= hs3;
    vs4 <= vs3;
    if (~vid3) begin
      {r4, g4, b4} <= 6'b000000;                              // blanking
    end else if ((outer3_r & ~inner3_r) | (hl & inner3_r)) begin
      {r4, g4, b4} <= 6'b111111;                              // rim + highlight
    end else if (inner3_r) begin
      {r4, g4, b4} <= {2'b01, gy3 | 2'b01, 2'b11};            // lighter body
    end else begin
      {r4, g4, b4} <= {2'b00, gy3, 2'b11};                    // blue -> cyan sky
    end
  end

  // Tiny VGA PMOD pinout: {hsync, B0, G0, R0, vsync, B1, G1, R1}
  assign uo_out  = {hs4, b4[0], g4[0], r4[0], vs4, b4[1], g4[1], r4[1]};
  assign uio_out = 8'b0;
  assign uio_oe  = 8'b0;

  // avoid unused-signal warnings
  wire _unused = &{ena, ui_in, uio_in, 1'b0};

endmodule
