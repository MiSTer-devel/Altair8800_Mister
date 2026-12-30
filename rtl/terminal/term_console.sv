// local terminal for the serial port, 80x45 text on the 1280x720 screen
// clk is 50MHz (uart, keyboard, screen control), clk_vid is the video clock
// F10 switches between the terminal and the front panel

module term_console #(
  parameter CLK_HZ  = 50000000,
  parameter BAUD    = 19200,
  parameter FONT_FILE = "./rtl/terminal/font8x8.hex"
) (
  input         clk,
  input         clk_vid,
  input         reset,        // clk_vid
  input         enable,       // clk_vid
  input         upper,        // clk_vid, force upper case
  input         rubout,       // clk_vid, backspace sends _
  input  [10:0] ps2_key,      // clk_vid
  input         term_rx,      // machine tx
  output        term_tx,      // machine rx
  input  [10:0] x,            // clk_vid, pixel position
  input  [9:0]  y,
  output reg [11:0] pixel,    // 4 clk_vid after x/y
  output        view          // clk_vid, 1 = show terminal
);
  localparam COLS = 80, ROWS = 45;
  localparam DIV  = CLK_HZ / BAUD;
  localparam [11:0] FG = 12'h8F8, BG = 12'h010;

  /////////////////  SYNC  /////////////////////////
  reg [1:0] rst_s = 2'b11, en_s = 0, up_s = 0, ru_s = 0;
  always @(posedge clk) begin
    rst_s <= {rst_s[0], reset};
    en_s  <= {en_s[0],  enable};
    up_s  <= {up_s[0],  upper};
    ru_s  <= {ru_s[0],  rubout};
  end
  wire rst = rst_s[1];
  wire en  = en_s[1];

  reg [2:0] tg = 0;          // ps2_key toggle
  reg [9:0] kd = 0, kd2 = 0; // key data
  always @(posedge clk) begin
    tg  <= {tg[1:0], ps2_key[10]};
    kd  <= ps2_key[9:0];
    kd2 <= kd;
  end
  wire key_ev = (tg[2] != tg[1]);

  /////////////////  KEYBOARD  /////////////////////////
  wire [7:0] k_ascii;
  wire k_valid, k_hot;
  term_keymap keymap (
    .clk(clk), .reset(rst), .upper(up_s[1]), .rubout(ru_s[1]),
    .ev(key_ev & en), .ps2_key(kd2),
    .ascii(k_ascii), .valid(k_valid), .hotkey(k_hot)
  );

  reg view_c = 0, en_d = 0;
  always @(posedge clk) begin
    en_d <= en;
    if (en & ~en_d) view_c <= 1'b1;        // show the terminal when enabled
    else if (!en)   view_c <= 1'b0;
    else if (k_hot) view_c <= ~view_c;
  end

  reg [1:0] view_s = 0;
  always @(posedge clk_vid) view_s <= {view_s[0], view_c};
  assign view = view_s[1];

  wire tx_busy, tx_line;
  term_uart_tx #(.DIV(DIV)) utx (
    .clk(clk), .reset(rst), .data(k_ascii),
    .start(k_valid & view_c & en), .busy(tx_busy), .tx(tx_line)
  );
  assign term_tx = tx_line;   // idle high

  /////////////////  SCREEN  /////////////////////////
  wire [7:0] r_data;
  wire r_valid;
  term_uart_rx #(.DIV(DIV)) urx (
    .clk(clk), .reset(rst), .rx(term_rx), .data(r_data), .valid(r_valid)
  );

  reg [6:0] cur_col = 0;
  reg [5:0] cur_row = 0;
  reg [5:0] top     = 0;           // ram row at the top of the screen

  reg [7:0] ram [0:4095];
  reg       we;
  reg [11:0] waddr;
  reg [7:0]  wdata;
  always @(posedge clk) if (we) ram[waddr] <= wdata;

  reg        pend = 0;
  reg [7:0]  pend_d;
  reg        clr = 0;
  reg [11:0] clr_addr;
  reg [12:0] clr_left;

  wire [6:0] sum  = {1'b0, top} + {1'b0, cur_row};
  wire [5:0] prow = (sum >= ROWS) ? sum - ROWS : sum[5:0];
  wire [11:0] cur_addr = prow * COLS + cur_col;

  // ram row cleared on scroll
  wire [11:0] top_addr = top * COLS;

  task automatic linefeed;
    begin
      if (cur_row == ROWS-1) begin
        top      <= (top == ROWS-1) ? 6'd0 : top + 1'b1;
        clr      <= 1'b1;
        clr_addr <= top_addr;
        clr_left <= COLS;
      end else cur_row <= cur_row + 1'b1;
    end
  endtask

  always @(posedge clk) begin
    we <= 1'b0;
    if (r_valid) begin pend <= 1'b1; pend_d <= r_data & 8'h7F; end

    if (rst) begin
      clr <= 1'b1; clr_addr <= 0; clr_left <= 13'd4096;
      cur_col <= 0; cur_row <= 0; top <= 0; pend <= 0;
    end else if (clr) begin
      we <= 1'b1; waddr <= clr_addr; wdata <= 8'h20;
      clr_addr <= clr_addr + 1'b1;
      clr_left <= clr_left - 1'b1;
      if (clr_left == 1) clr <= 1'b0;
    end else if (pend && !r_valid) begin
      pend <= 1'b0;
      if (pend_d >= 8'h20 && pend_d < 8'h7F) begin
        we <= 1'b1; waddr <= cur_addr; wdata <= pend_d;
        if (cur_col == COLS-1) begin cur_col <= 0; linefeed; end
        else cur_col <= cur_col + 1'b1;
      end else case (pend_d)
        8'h0D: cur_col <= 0;
        8'h0A: linefeed;
        8'h08, 8'h7F: if (cur_col != 0) cur_col <= cur_col - 1'b1;
        8'h09: cur_col <= ((cur_col | 7'd7) + 1'b1 >= COLS) ? COLS-1 : (cur_col | 7'd7) + 1'b1;
        8'h0C: begin
                 clr <= 1'b1; clr_addr <= 0; clr_left <= 13'd4096;
                 cur_col <= 0; cur_row <= 0; top <= 0;
               end
        default: ;
      endcase
    end
  end

  /////////////////  PIXELS  /////////////////////////
  reg [7:0] font [0:1023];
  initial $readmemh(FONT_FILE, font);

  // cursor and scroll position, latched once per frame
  reg [6:0] cc1, cc2, lat_col = 0;
  reg [5:0] cr1, cr2, lat_row = 0, tp1, tp2, lat_top = 0;
  reg [4:0] frame = 0;
  always @(posedge clk_vid) begin
    cc1 <= cur_col; cc2 <= cc1;
    cr1 <= cur_row; cr2 <= cr1;
    tp1 <= top;     tp2 <= tp1;
    if (x == 0 && y == 0) begin
      lat_col <= cc2; lat_row <= cr2; lat_top <= tp2;
      frame   <= frame + 1'b1;
    end
  end

  wire [5:0] row0 = y[9:4];
  wire [6:0] col0 = x[10:4];
  wire [6:0] vsum = {1'b0, lat_top} + {1'b0, row0};
  wire [5:0] vrow = (vsum >= ROWS) ? vsum - ROWS : vsum[5:0];

  reg [11:0] raddr;
  reg [2:0]  gx1, gy1, gx2, gy2, gx3;
  reg        cur1, cur2, cur3;
  reg [7:0]  ch, fbyte;

  always @(posedge clk_vid) begin
    // char address
    raddr <= vrow * COLS + col0;
    gx1   <= x[3:1];
    gy1   <= y[3:1];
    cur1  <= (row0 == lat_row) && (col0 == lat_col);
    // char ram
    ch    <= ram[raddr];
    gx2 <= gx1; gy2 <= gy1; cur2 <= cur1;
    // font rom
    fbyte <= font[{ch[6:0], gy2}];
    gx3 <= gx2; cur3 <= cur2;
    // pixel
    pixel <= (fbyte[gx3] ^ (cur3 & frame[4])) ? FG : BG;
  end
endmodule
