# Official build with the RISC-V GNU toolchain: assembly -> .elf/.bin/.dump.
#   make            build every *.s into build/
#   make check      verify each build/*.bin is bit-identical to its ROM
TOOLCHAIN ?= $(HOME)/opt/riscv/bin/riscv64-unknown-elf-
ARCH      := -march=rv32i_zmmul -mabi=ilp32
SRCS      := $(wildcard *.s)
NAMES     := $(SRCS:.s=)

all: $(NAMES:%=build/%.bin) $(NAMES:%=build/%.dump)

build:
	mkdir -p build
build/%.o: %.s | build
	$(TOOLCHAIN)as $(ARCH) -o $@ $<
build/%.elf: build/%.o
	$(TOOLCHAIN)ld -m elf32lriscv -Ttext=0x00400000 -e _start -o $@ $<
build/%.bin: build/%.elf
	$(TOOLCHAIN)objcopy -O binary $< $@
build/%.dump: build/%.elf
	$(TOOLCHAIN)objdump -d $< > $@

check: all
	python3 ../sim/check_rom.py build

clean:
	rm -rf build
.PHONY: all check clean
