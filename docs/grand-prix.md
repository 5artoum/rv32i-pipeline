# CPU Grand Prix

`sw/GrandPrix.asm` is a board demo that shows how much each hardware improvement speeds up the processor. It times three benchmarks on three configurations of the CPU and replays the result as a race on the OLED display.

## How it works

1. **Make the data.** Shake the board and the accelerometer readings become the input data. Press the left button to skip shaking and seed the data from the cycle counter instead.
2. **Run every benchmark in two builds.** The nop-padded build has 3 nops between dependent instructions and 2 after every branch or jump, which is what the pipeline needed before the hazard unit. The no-nop build relies on the hazard unit. Both builds are timed with the cycle counter and must produce the same checksum.
3. **Compare three configurations.**
   - Classic: the nop-padded build with the predictor off (the original CPU).
   - Hazard unit: the no-nop build with the predictor off.
   - Hazard unit and predictor: the no-nop build with the predictor on. Flipping the predictor switch reruns everything.

## Benchmarks

| Benchmark | Work | What it stresses |
| --- | --- | --- |
| Sort | Bubble sort of 48 numbers | Load-use hazards, data-dependent branches |
| CRC | CRC-32 of 48 words | Long dependency chains, an unpredictable branch per bit |
| Sieve | Primes up to 500 | Tight, predictable loops |

## Controls

| Input | Action |
| --- | --- |
| DIP 15 | Branch predictor on or off |
| DIP 11–10 | Benchmark shown on the 7-segment display: 0 sort, 1 CRC, 2 sieve, 3 total |
| DIP 14–13 | 7-segment shows cycles for configuration 0, 1 or 2, or 3 = speedup × 100 |
| DIP 12 | 7-segment shows the benchmark's checksum instead |
| Left button | Skip shaking, or replay the race |
| Right button | Next OLED screen |
| Center button | New data (shake again) |

## Outputs

- **OLED screens:** the race replay (red = classic, yellow = hazard unit, green = hazard unit and predictor), the sorted data as bars, a CRC "identicon" and a map of the primes.
- **LEDs 2–0:** both builds agree for sort, CRC and sieve.
- **LED 3:** all three configurations have been measured.
- **LEDs 5–4:** current OLED screen. **LED 7:** predictor switch.
