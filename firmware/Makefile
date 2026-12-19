CROSS ?= riscv64-unknown-elf-
CC := $(CROSS)gcc

APP ?= hello
IMEM_WORDS ?= 4096
DMEM_WORDS ?= 4096

ROOT := ..
BUILD_DIR := build/$(APP)
COMMON_DIR := common
APP_DIR := $(APP)
ELF := $(BUILD_DIR)/$(APP).elf
MAP := $(BUILD_DIR)/$(APP).map
PROGRAM_MEM := $(ROOT)/program.mem
DATA_MEM := $(ROOT)/memory.mem

CFLAGS := -march=rv32i -mabi=ilp32 -O2 -ffreestanding -nostdlib \
           -Wall -Wextra -Werror -I$(COMMON_DIR)
LDFLAGS := -Wl,-T,$(COMMON_DIR)/linker.ld -Wl,-Map,$(MAP)
COMMON_C := $(COMMON_DIR)/uart.c $(COMMON_DIR)/gpio.c

.PHONY: all clean list FORCE

all: $(PROGRAM_MEM) $(DATA_MEM)

$(PROGRAM_MEM) $(DATA_MEM) &: FORCE $(ELF) elf_to_mem.py
	python3 elf_to_mem.py $(ELF) \
		--imem-words $(IMEM_WORDS) --dmem-words $(DMEM_WORDS) \
		--program-out $(PROGRAM_MEM) --data-out $(DATA_MEM)

$(ELF): $(COMMON_DIR)/startup.S $(COMMON_DIR)/linker.ld \
		$(COMMON_C) $(APP_DIR)/main.c
	mkdir -p $(BUILD_DIR)
	$(CC) $(CFLAGS) $(LDFLAGS) -o $@ \
		$(COMMON_DIR)/startup.S $(COMMON_C) $(APP_DIR)/main.c -lgcc

list:
	@echo "Available applications: hello echo cpu_test ddr3_test shell"

clean:
	rm -rf build

FORCE:
