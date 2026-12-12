# Simulate the CPU with Icarus Verilog (free, open source). No Vivado needed.
#   make sim     build and run the self-checking Sieve testbench (about a minute)
#   make clean   remove build output
#
# Install Icarus: macOS `brew install icarus-verilog`, Ubuntu `sudo apt install iverilog`

RTL   := $(wildcard rtl/*.v)
TB    := sim/test_Wrapper_Sieve.v
BUILD := build

.PHONY: sim clean

sim: $(BUILD)/tb
	cd $(BUILD) && vvp -n tb | grep -v "PASS OLED cell"

$(BUILD)/tb: $(RTL) $(TB) mem/AA_IROM.mem mem/AA_DMEM.mem
	mkdir -p $(BUILD)
	cp mem/AA_IROM.mem mem/AA_DMEM.mem $(BUILD)/
	iverilog -g2012 -o $@ $(RTL) $(TB)

clean:
	rm -rf $(BUILD)
