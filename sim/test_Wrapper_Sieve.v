`timescale 1ns / 1ps
// Testbench for Sieve_Demo.asm (CG3207 Asst 4). Module name test_Wrapper_Sieve; set it as the simulation top.
// Load mem_Sieve_Demo/AA_IROM.mem and AA_DMEM.mem. Only the board outputs are checked, so it also works post-synthesis.
// The OLED is checked through a copy of the frame built from OLED_Write / OLED_Col / OLED_Row / OLED_Data.
// Run time: about 26 ms (set xsim.simulate.runtime to 30ms, or -all).

module test_Wrapper_Sieve #(
	parameter N_LEDs_OUT = 8,
	parameter N_DIPs = 16,
	parameter N_PBs = 3
)();

reg [N_DIPs-1:0] DIP = 0;
reg [N_PBs-1:0] PB = 0;
wire [N_LEDs_OUT-1:0] LED_OUT;
wire [6:0] LED_PC;
wire [31:0] SEVENSEGHEX;
wire [7:0] UART_TX;
reg UART_TX_ready = 0;
wire UART_TX_valid;
reg [7:0] UART_RX = 0;
reg UART_RX_valid = 0;
wire UART_RX_ack;
wire OLED_Write;
wire [6:0] OLED_Col;
wire [5:0] OLED_Row;
wire [23:0] OLED_Data;
reg [31:0] ACCEL_Data = 0;
wire ACCEL_DReady;
reg RESET = 0;
reg CLK = 0;

integer pass_count = 0;
integer fail_count = 0;
integer fast_off, nop_off, fast_on, nop_on, speedup;
reg [23:0] frame [0:96*64-1];

Wrapper dut(DIP, PB, LED_OUT, LED_PC, SEVENSEGHEX, UART_TX, UART_TX_ready, UART_TX_valid, UART_RX, UART_RX_valid, UART_RX_ack, OLED_Write, OLED_Col, OLED_Row, OLED_Data, ACCEL_Data, ACCEL_DReady, RESET, CLK);

always @(posedge CLK)
	if (OLED_Write) frame[OLED_Row * 96 + OLED_Col] <= OLED_Data;

// 8-bit colour (3R 3G 2B) as the Wrapper expands it
function [23:0] rgb;
	input [7:0] c;
	rgb = {c[7:5], 5'd0, c[4:2], 5'd0, c[1:0], 6'd0};
endfunction

// number of lit pixels in one column of the bar area
function integer bar;
	input integer x;
	integer y;
	begin
		bar = 0;
		for (y = 0; y < 64; y = y + 1)
			if (frame[y * 96 + x] !== 24'd0) bar = bar + 1;
	end
endfunction

// number of primes <= n
function integer pi;
	input integer n;
	integer i, j, prime, count;
	begin
		count = 0;
		for (i = 2; i <= n; i = i + 1) begin
			prime = 1;
			for (j = 2; j * j <= i; j = j + 1)
				if (i % j == 0) prime = 0;
			count = count + prime;
		end
		pi = count;
	end
endfunction

function [31:0] bcd;
	input integer v;
	integer k;
	begin
		bcd = 0;
		for (k = 0; k < 8; k = k + 1) begin
			bcd[4*k +: 4] = v % 10;
			v = v / 10;
		end
	end
endfunction

function integer from_bcd;
	input [31:0] b;
	integer k;
	begin
		from_bcd = 0;
		for (k = 7; k >= 0; k = k - 1)
			from_bcd = from_bcd * 10 + b[4*k +: 4];
	end
endfunction

// wait until the 7-seg shows expected (or give up after 400k cycles), then report
task expect_7seg;
	input [31:0] expected;
	input [8*40-1:0] what;
	integer t;
	begin
		t = 0;
		while (SEVENSEGHEX !== expected && t < 400000) begin
			@(posedge CLK); t = t + 1;
		end
		if (SEVENSEGHEX === expected) begin
			$display("[%0t] PASS %0s: 7-seg = %h", $time, what, SEVENSEGHEX);
			pass_count = pass_count + 1;
		end
		else begin
			$display("[%0t] FAIL %0s: 7-seg = %h, expected %h", $time, what, SEVENSEGHEX, expected);
			fail_count = fail_count + 1;
		end
	end
endtask

// set the DIPs and wait for the LEDs to show the new mode / predictor bit (the reruns are done by then)
// cell i of the prime map starts at pixel (2*(i%32), 2*(i/32))
task expect_cell;
	input integer i;
	input [7:0] colour;
	input [8*40-1:0] what;
	reg [23:0] got;
	begin
		got = frame[(2 * (i / 32)) * 96 + 2 * (i % 32)];
		if (got === rgb(colour)) pass_count = pass_count + 1;
		else begin
			$display("[%0t] FAIL OLED cell %0d (%0s): %h, expected %h", $time, i, what, got, rgb(colour));
			fail_count = fail_count + 1;
		end
	end
endtask

task expect_bars;
	input integer red_h, green_h;
	begin
		if (bar(70) == red_h && bar(88) == green_h) begin
			$display("[%0t] PASS OLED bars: red %0d px, green %0d px", $time, red_h, green_h);
			pass_count = pass_count + 1;
		end
		else begin
			$display("[%0t] FAIL OLED bars: red %0d px, green %0d px, expected %0d, %0d", $time, bar(70), bar(88), red_h, green_h);
			fail_count = fail_count + 1;
		end
	end
endtask

task set_dip;
	input [15:0] value;
	integer t;
	begin
		DIP = value;
		t = 0;
		while (LED_OUT !== {value[15], 3'b000, 4'b0001 << value[14:13]} && t < 400000) begin
			@(posedge CLK); t = t + 1;
		end
		repeat (2000) @(posedge CLK);
	end
endtask

task press;
	input [2:0] button;
	begin
		PB = button;
		repeat (2000) @(posedge CLK);
		PB = 0;
		repeat (2000) @(posedge CLK);
	end
endtask

initial begin
RESET = 1; #10;
RESET = 0;

// mode 00: N and the number of primes <= N
set_dip(16'd100);
expect_7seg({bcd(100) << 16} | bcd(pi(100)), "N = 100");
set_dip(16'd1000);
expect_7seg({bcd(1000) << 16} | bcd(pi(1000)), "N = 1000");
set_dip(16'd1023);
expect_7seg({bcd(1023) << 16} | bcd(pi(1023)), "N = 1023");
set_dip(16'd2);
expect_7seg({bcd(2) << 16} | bcd(1), "N = 2");
set_dip(16'd1);
expect_7seg({bcd(1) << 16} | bcd(0), "N = 1 (no primes)");

// BTNR walks through the primes, BTNC goes back
set_dip(16'd30);
expect_7seg({bcd(30) << 16} | bcd(10), "N = 30");
expect_cell(1, 8'h49, "1 is not prime");
expect_cell(7, 8'h1C, "7 is prime");
expect_cell(9, 8'h49, "9 is not prime");
expect_cell(29, 8'h1C, "29 is prime");
expect_cell(31, 8'h00, "31 > N");
press(3'b001);
expect_7seg({bcd(1) << 16} | bcd(2), "1st prime");
expect_cell(2, 8'hFC, "2 highlighted");
press(3'b001);
expect_7seg({bcd(2) << 16} | bcd(3), "2nd prime");
expect_cell(2, 8'h1C, "2 back to green");
expect_cell(3, 8'hFC, "3 highlighted");
press(3'b001);
expect_7seg({bcd(3) << 16} | bcd(5), "3rd prime");
press(3'b010);
expect_7seg({bcd(30) << 16} | bcd(10), "BTNC back to summary");

// cycle counts, predictor off then on
set_dip(16'd1000 | 16'h2000);
fast_off = from_bcd(SEVENSEGHEX);
set_dip(16'd1000 | 16'h4000);
nop_off = from_bcd(SEVENSEGHEX);
set_dip(16'd1000 | 16'h6000);
speedup = from_bcd(SEVENSEGHEX);
$display("Predictor off: sieve_fast %0d cycles, sieve_nop %0d cycles, speedup x100 = %0d", fast_off, nop_off, speedup);
if (fast_off > 0 && fast_off < nop_off && speedup == nop_off * 100 / fast_off) pass_count = pass_count + 1;
else begin $display("FAIL cycle counts / speedup (predictor off)"); fail_count = fail_count + 1; end
expect_bars(60, fast_off * 60 / nop_off);

set_dip(16'd1000 | 16'h2000 | 16'h8000);
fast_on = from_bcd(SEVENSEGHEX);
set_dip(16'd1000 | 16'h4000 | 16'h8000);
nop_on = from_bcd(SEVENSEGHEX);
$display("Predictor on:  sieve_fast %0d cycles, sieve_nop %0d cycles", fast_on, nop_on);
if (fast_on < fast_off) begin
	$display("Predictor saves %0d cycles on sieve_fast (%0d%%)", fast_off - fast_on, 100 * (fast_off - fast_on) / fast_off);
	pass_count = pass_count + 1;
end
else begin $display("FAIL predictor did not reduce the cycle count"); fail_count = fail_count + 1; end
expect_bars(nop_on * 60 / nop_off, fast_on * 60 / nop_off);

set_dip(16'd1000 | 16'h8000);
expect_7seg({bcd(1000) << 16} | bcd(pi(1000)), "N = 1000, predictor on");

$display("Passed: %0d, Failed: %0d", pass_count, fail_count);
if (fail_count == 0) $display("*** ALL TESTS PASSED! ***");
else $display("*** %0d TESTS FAILED ***", fail_count);
$finish;
end

always begin
	#5 CLK = ~CLK;
end

endmodule
