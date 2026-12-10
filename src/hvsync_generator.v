`default_nettype none

// 640x480 @ 60 Hz VGA timing, 25.175 MHz pixel clock
module hvsync_generator (
    input  wire       clk,
    input  wire       reset,
    output wire       hsync,
    output wire       vsync,
    output wire       display_on,
    output reg  [9:0] hpos,
    output reg  [9:0] vpos
);
  localparam H_DISPLAY = 640, H_FRONT = 16, H_SYNC = 96, H_BACK = 48;
  localparam V_DISPLAY = 480, V_FRONT = 10, V_SYNC = 2,  V_BACK = 33;
  localparam H_TOTAL = H_DISPLAY + H_FRONT + H_SYNC + H_BACK;  // 800
  localparam V_TOTAL = V_DISPLAY + V_FRONT + V_SYNC + V_BACK;  // 525

  assign hsync      = ~(hpos >= H_DISPLAY + H_FRONT && hpos < H_DISPLAY + H_FRONT + H_SYNC);
  assign vsync      = ~(vpos >= V_DISPLAY + V_FRONT && vpos < V_DISPLAY + V_FRONT + V_SYNC);
  assign display_on = (hpos < H_DISPLAY) && (vpos < V_DISPLAY);

  always @(posedge clk) begin
    if (reset) begin
      hpos <= 10'd0;
      vpos <= 10'd0;
    end else if (hpos == H_TOTAL - 1) begin
      hpos <= 10'd0;
      vpos <= (vpos == V_TOTAL - 1) ? 10'd0 : vpos + 10'd1;
    end else begin
      hpos <= hpos + 10'd1;
    end
  end
endmodule
