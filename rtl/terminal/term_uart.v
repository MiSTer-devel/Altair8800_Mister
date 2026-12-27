// 8N1 uart for the local terminal
// DIV is clocks per bit

module term_uart_rx #(parameter DIV = 2604) (
  input        clk,
  input        reset,
  input        rx,
  output reg [7:0] data,
  output reg   valid      // pulse per byte
);
  reg [1:0]  sync = 2'b11;
  reg [1:0]  state = 0;   // 0 idle, 1 start, 2 data, 3 stop
  reg [15:0] cnt = 0;
  reg [2:0]  bitn = 0;
  reg [7:0]  shift = 0;

  always @(posedge clk) begin
    sync  <= {sync[0], rx};
    valid <= 1'b0;
    if (reset) begin
      state <= 0;
    end else case (state)
      0: if (!sync[1]) begin state <= 1; cnt <= DIV/2; end
      1: if (cnt == 0) begin           // middle of start bit
           if (!sync[1]) begin state <= 2; cnt <= DIV-1; bitn <= 0; end
           else state <= 0;
         end else cnt <= cnt - 1'b1;
      2: if (cnt == 0) begin
           shift <= {sync[1], shift[7:1]};
           cnt   <= DIV-1;
           if (bitn == 7) state <= 3; else bitn <= bitn + 1'b1;
         end else cnt <= cnt - 1'b1;
      3: if (cnt == 0) begin
           state <= 0;
           if (sync[1]) begin data <= shift; valid <= 1'b1; end
         end else cnt <= cnt - 1'b1;
    endcase
  end
endmodule

module term_uart_tx #(parameter DIV = 2604) (
  input        clk,
  input        reset,
  input  [7:0] data,
  input        start,     // ignored while busy
  output       busy,
  output       tx
);
  reg [9:0]  sh = 10'h3FF;
  reg [3:0]  n = 0;
  reg [15:0] cnt = 0;

  assign busy = (n != 0);
  assign tx   = sh[0];

  always @(posedge clk) begin
    if (reset) begin
      sh <= 10'h3FF; n <= 0;
    end else if (n == 0) begin
      if (start) begin sh <= {1'b1, data, 1'b0}; n <= 4'd10; cnt <= DIV-1; end
    end else if (cnt == 0) begin
      sh  <= {1'b1, sh[9:1]};
      n   <= n - 1'b1;
      cnt <= DIV-1;
    end else cnt <= cnt - 1'b1;
  end
endmodule
