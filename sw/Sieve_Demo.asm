# Sieve_Demo.asm - CG3207 Asst 4 demo program: prime counter / explorer with a built-in benchmark.
#
# Inputs:  DIP[9:0]   = N (counts the primes <= N, N up to 1023)
#          DIP[14:13] = what the 7-seg shows (see below)
#          DIP[15]    = branch predictor on/off (read by the hardware, not by this program)
#          BTNR       = show the next prime, BTNC = back to the summary
# Outputs: 7-seg (decimal)
#          mode 00: NNNN CCCC = N and the number of primes <= N; after BTNR: KKKK PPPP = k-th prime
#          mode 01: cycles taken by sieve_fast (no nops, relies on the hazard unit)
#          mode 10: cycles taken by sieve_nop (same algorithm, nop-padded for a CPU without hazard hardware)
#          mode 11: speedup x100 = cycles(sieve_nop) * 100 / cycles(sieve_fast)
#          LED[7] = predictor switch, LED[3:0] = mode (one-hot)
#          OLED (PmodOLEDrgb on JB): left 64x64 = prime map, cell i = 2x2 pixels, 32 cells per row
#            (green = prime, grey = not prime, yellow = prime shown on the 7-seg, black = beyond N);
#          right = cycle bars on one scale, red = sieve_nop, green = sieve_fast
# Any DIP change reruns both sieves, so flipping DIP[15] updates the cycle counts live.
# Needs DMEM_DEPTH_BITS = 12 in Wrapper.v (1024-word flags array).

.eqv LED_OFF 0x60
.eqv DIP_OFF 0x64
.eqv PB_OFF 0x68
.eqv SEVENSEG_OFF 0x80
.eqv CYCLE_OFF 0xA0
.eqv OLED_COL_OFF 0x20
.eqv OLED_ROW_OFF 0x24
.eqv OLED_DATA_OFF 0x28
.eqv OLED_CTRL_OFF 0x2C
.eqv DEBOUNCE 20000
.eqv BAR_H 60
.eqv BLACK 0x00
.eqv GREY 0x49
.eqv GREEN 0x1C
.eqv YELLOW 0xFC
.eqv RED 0xE0

# s0 = MMIO base, s1 = flags base, s2 = last DIP value, s3 = N, s4 = number of primes
# s5 = cycles of sieve_nop, s6 = cycles of sieve_fast, s7 = k (0 = summary), s8 = k-th prime
# s9 = last PB value, s10 / s11 = temporaries kept across calls
# tp = bar scale: the largest sieve_nop cycle count seen for this N

.text
main:
lui s0, 0xFFFF0
la s1, flags
addi s2, zero, -1 # forces a first run
addi s9, zero, 0
addi s3, zero, 0
addi tp, zero, 0

loop:
lw t0, DIP_OFF(s0)
beq t0, s2, buttons

# DIP changed: run both versions and time them
addi s2, t0, 0
andi t1, t0, 0x3FF
beq t1, s3, same_n
addi tp, zero, 0 # new N: restart the bar scale
same_n:
addi s3, t1, 0
lw s10, CYCLE_OFF(s0)
addi a0, s3, 0
addi a1, s1, 0
jal ra, sieve_nop
lw t1, CYCLE_OFF(s0)
sub s5, t1, s10
lw s10, CYCLE_OFF(s0)
addi a0, s3, 0
addi a1, s1, 0
jal ra, sieve_fast
lw t1, CYCLE_OFF(s0)
sub s6, t1, s10
addi s4, a0, 0
addi s7, zero, 0
addi s8, zero, 1
bgeu tp, s5, scale_ok
addi tp, s5, 0
scale_ok:
jal ra, draw

buttons:
lw t0, PB_OFF(s0)
xor t1, t0, s9
and t1, t1, t0 # buttons that were just pressed
addi s9, t0, 0
andi t2, t1, 1
bne t2, zero, next_prime # BTNR
andi t2, t1, 2
bne t2, zero, summary # BTNC
jal zero, show

# k-th prime: search flags[] after the current prime; past N goes back to the summary
next_prime:
addi t3, s8, 1
slli t4, t3, 2
add t4, s1, t4
np_loop:
blt s3, t3, summary
lw t5, 0(t4)
beq t5, zero, np_found
addi t3, t3, 1
addi t4, t4, 4
jal zero, np_loop
np_found:
addi s7, s7, 1
addi s8, t3, 0
jal ra, draw
jal zero, release
summary:
addi s7, zero, 0
addi s8, zero, 1
jal ra, draw

# wait for the button to be released, then let it settle
release:
lw t0, PB_OFF(s0)
bne t0, zero, release
li t0, DEBOUNCE
db_loop:
addi t0, t0, -1
bne t0, zero, db_loop
addi s9, zero, 0

show:
srli t1, s2, 13
andi t1, t1, 3
beq t1, zero, show_primes
addi t2, zero, 1
beq t1, t2, show_fast
addi t2, zero, 2
beq t1, t2, show_nop
addi t2, zero, 100
mul a0, s5, t2
divu a0, a0, s6
jal ra, to_bcd
jal zero, out
show_fast:
addi a0, s6, 0
jal ra, to_bcd
jal zero, out
show_nop:
addi a0, s5, 0
jal ra, to_bcd
jal zero, out
show_primes:
addi a0, s3, 0
addi s11, s4, 0
beq s7, zero, show_pair
addi a0, s7, 0
addi s11, s8, 0
show_pair:
jal ra, to_bcd
slli s10, a0, 16
addi a0, s11, 0
jal ra, to_bcd
or a0, a0, s10

out:
sw a0, SEVENSEG_OFF(s0)
srli t1, s2, 13
andi t1, t1, 3
addi t2, zero, 1
sll t2, t2, t1
srli t3, s2, 15
andi t3, t3, 1
slli t3, t3, 7
or t2, t2, t3
sw t2, LED_OFF(s0)
jal zero, loop

# Redraws the whole OLED, row by row (96 x 64 pixel writes).
draw:
addi t0, zero, 1
sw t0, OLED_CTRL_OFF(s0) # vary_col mode first: clears the autoadvance flag left by the last draw
sw zero, OLED_COL_OFF(s0)
addi t0, zero, 4
sw t0, OLED_CTRL_OFF(s0) # row-major autoadvance, 8-bit colour
sw zero, OLED_ROW_OFF(s0)
sw zero, OLED_COL_OFF(s0)
addi t0, zero, BAR_H
mul a4, s5, t0
divu a4, a4, tp # red bar height
mul a5, s6, t0
divu a5, a5, tp # green bar height
addi a6, zero, 0
beq s7, zero, dr_start
addi a6, s8, 0 # cell to highlight
dr_start:
addi t1, zero, 0 # y
dr_y:
addi t2, zero, 63
sub a7, t2, t1 # rows from the bottom
srli t3, t1, 1
slli t3, t3, 5 # first cell of this row
addi t2, zero, 0 # x
dr_x:
addi t0, zero, BLACK
addi t4, zero, 64
bge t2, t4, dr_bar
srli t4, t2, 1
add t4, t3, t4 # cell i
blt s3, t4, dr_put
addi t0, zero, GREY
addi t5, zero, 2
blt t4, t5, dr_put
slli t5, t4, 2
add t5, s1, t5
lw t5, 0(t5)
bne t5, zero, dr_put
addi t0, zero, GREEN
bne t4, a6, dr_put
addi t0, zero, YELLOW
jal zero, dr_put
dr_bar:
addi t4, t2, -68 # red bar: x = 68..78
sltiu t5, t4, 11
beq t5, zero, dr_bar2
bgeu a7, a4, dr_put
addi t0, zero, RED
jal zero, dr_put
dr_bar2:
addi t4, t2, -84 # green bar: x = 84..94
sltiu t5, t4, 11
beq t5, zero, dr_put
bgeu a7, a5, dr_put
addi t0, zero, GREEN
dr_put:
sw t0, OLED_DATA_OFF(s0)
addi t2, t2, 1
addi t4, zero, 96
blt t2, t4, dr_x
addi t1, t1, 1
addi t4, zero, 64
blt t1, t4, dr_y
jalr zero, 0(ra)

# a0 = value (< 10^8). Returns a0 = the value as 8 BCD digits.
to_bcd:
addi t0, zero, 0
addi t1, zero, 0
addi t2, zero, 10
bcd_loop:
divu t3, a0, t2
mul t4, t3, t2
sub t4, a0, t4
sll t4, t4, t1
or t0, t0, t4
addi t1, t1, 4
addi a0, t3, 0
bne a0, zero, bcd_loop
addi a0, t0, 0
jalr zero, 0(ra)

# Sieve of Eratosthenes. a0 = N, a1 = &flags[0]. Returns a0 = number of primes <= N.
# flags[i] = 1 once i is known to be composite.
sieve_fast:
addi t0, zero, 2
blt a0, t0, sf_zero
addi t0, zero, 0
addi t1, a1, 0
sf_clr:
sw zero, 0(t1)
addi t1, t1, 4
addi t0, t0, 1
bge a0, t0, sf_clr
addi t0, zero, 2 # i
slli t6, a0, 2
addi a2, zero, 1
add t6, a1, t6 # t6 = &flags[N]
sf_outer:
mul t2, t0, t0
blt a0, t2, sf_count # stop once i*i > N
slli t3, t0, 2
add t3, a1, t3
lw t4, 0(t3)
bne t4, zero, sf_next # i is composite: nothing to mark
slli t5, t0, 2 # step = i words
slli t3, t2, 2
add t3, a1, t3 # start at flags[i*i]
sf_mark:
sw a2, 0(t3)
add t3, t3, t5
bgeu t6, t3, sf_mark
sf_next:
addi t0, t0, 1
jal zero, sf_outer
sf_count:
addi t1, a1, 8
addi a3, zero, 0
sf_cnt:
lw t4, 0(t1)
sltiu t4, t4, 1
add a3, a3, t4
addi t1, t1, 4
bgeu t6, t1, sf_cnt
addi a0, a3, 0
jalr zero, 0(ra)
sf_zero:
addi a0, zero, 0
jalr zero, 0(ra)

# The same sieve for a pipeline without hazard hardware: 3 nops between dependent
# instructions and 2 nops after every branch / jump.
sieve_nop:
addi t0, zero, 2
nop
nop
nop
blt a0, t0, sn_zero
nop
nop
addi t0, zero, 0
addi t1, a1, 0
nop
nop
nop
sn_clr:
sw zero, 0(t1)
addi t1, t1, 4
addi t0, t0, 1
nop
nop
nop
bge a0, t0, sn_clr
nop
nop
addi t0, zero, 2
slli t6, a0, 2
addi a2, zero, 1
nop
nop
add t6, a1, t6
nop
nop
nop
sn_outer:
mul t2, t0, t0
nop
nop
nop
blt a0, t2, sn_count
nop
nop
slli t3, t0, 2
nop
nop
nop
add t3, a1, t3
nop
nop
nop
lw t4, 0(t3)
nop
nop
nop
bne t4, zero, sn_next
nop
nop
slli t5, t0, 2
slli t3, t2, 2
nop
nop
nop
add t3, a1, t3
nop
nop
nop
sn_mark:
sw a2, 0(t3)
add t3, t3, t5
nop
nop
nop
bgeu t6, t3, sn_mark
nop
nop
sn_next:
addi t0, t0, 1
jal zero, sn_outer
nop
nop
sn_count:
addi t1, a1, 8
addi a3, zero, 0
nop
nop
nop
sn_cnt:
lw t4, 0(t1)
nop
nop
nop
sltiu t4, t4, 1
nop
nop
nop
add a3, a3, t4
addi t1, t1, 4
nop
nop
nop
bgeu t6, t1, sn_cnt
nop
nop
addi a0, a3, 0
jalr zero, 0(ra)
nop
nop
sn_zero:
addi a0, zero, 0
jalr zero, 0(ra)
nop
nop

.data
flags: .space 4096
