// ps2 scancode to ascii
// hotkey pulses on F10, nothing is sent for it

module term_keymap (
  input        clk,
  input        reset,
  input        upper,          // force upper case
  input        rubout,         // backspace sends _ instead of 0x08
  input        ev,             // new key event
  input  [9:0] ps2_key,
  output reg [7:0] ascii,
  output reg   valid,
  output reg   hotkey
);
  localparam F10 = 8'h09;

  reg shift = 0, ctrl = 0, caps = 0;

  function [7:0] map(input [7:0] sc, input sh);
    case (sc)
      8'h0E: map = sh ? "~" : "`";
      8'h16: map = sh ? "!" : "1";
      8'h1E: map = sh ? "@" : "2";
      8'h26: map = sh ? "#" : "3";
      8'h25: map = sh ? "$" : "4";
      8'h2E: map = sh ? "%" : "5";
      8'h36: map = sh ? "^" : "6";
      8'h3D: map = sh ? "&" : "7";
      8'h3E: map = sh ? "*" : "8";
      8'h46: map = sh ? "(" : "9";
      8'h45: map = sh ? ")" : "0";
      8'h4E: map = sh ? "_" : "-";
      8'h55: map = sh ? "+" : "=";
      8'h15: map = "q";  8'h1D: map = "w";  8'h24: map = "e";  8'h2D: map = "r";
      8'h2C: map = "t";  8'h35: map = "y";  8'h3C: map = "u";  8'h43: map = "i";
      8'h44: map = "o";  8'h4D: map = "p";
      8'h1C: map = "a";  8'h1B: map = "s";  8'h23: map = "d";  8'h2B: map = "f";
      8'h34: map = "g";  8'h33: map = "h";  8'h3B: map = "j";  8'h42: map = "k";
      8'h4B: map = "l";
      8'h1A: map = "z";  8'h22: map = "x";  8'h21: map = "c";  8'h2A: map = "v";
      8'h32: map = "b";  8'h31: map = "n";  8'h3A: map = "m";
      8'h54: map = sh ? "{" : "[";
      8'h5B: map = sh ? "}" : "]";
      8'h5D: map = sh ? "|" : 8'h5C;   // backslash
      8'h4C: map = sh ? ":" : ";";
      8'h52: map = sh ? 8'h22 : "'";   // double quote
      8'h41: map = sh ? "<" : ",";
      8'h49: map = sh ? ">" : ".";
      8'h4A: map = sh ? "?" : "/";
      8'h29: map = " ";
      8'h5A: map = 8'h0D;   // Enter
      8'h66: map = 8'h08;   // Backspace
      8'h0D: map = 8'h09;   // Tab
      8'h76: map = 8'h1B;   // Esc
      default: map = 8'h00;
    endcase
  endfunction

  wire pressed = ps2_key[9];
  wire ext     = ps2_key[8];
  wire [7:0] sc = ps2_key[7:0];

  reg [7:0] c;
  reg is_letter;

  always @(posedge clk) begin
    valid  <= 1'b0;
    hotkey <= 1'b0;
    if (reset) begin
      shift <= 0; ctrl <= 0; caps <= 0;
    end else if (ev) begin
      if (!ext && (sc == 8'h12 || sc == 8'h59)) shift <= pressed;
      else if (sc == 8'h14)                     ctrl  <= pressed;   // ctrl
      else if (pressed && !ext) begin
        if (sc == 8'h58) caps <= ~caps;
        else if (sc == F10) hotkey <= 1'b1;
        else begin
          c = map(sc, shift);
          is_letter = (c >= "a" && c <= "z");
          if (is_letter && (shift ^ caps || upper)) c = c - 8'd32;
          if (ctrl && is_letter)  c = c & 8'h1F;
          if (sc == 8'h66 && rubout) c = 8'h5F;
          if (c != 8'h00) begin ascii <= c; valid <= 1'b1; end
        end
      end
    end
  end
endmodule
