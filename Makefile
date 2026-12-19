APP ?= hello
IMEM_WORDS ?= 4096
DMEM_WORDS ?= 4096

.PHONY: all clean list

all:
	$(MAKE) -C firmware APP=$(APP) IMEM_WORDS=$(IMEM_WORDS) DMEM_WORDS=$(DMEM_WORDS)

list:
	$(MAKE) -C firmware list

clean:
	$(MAKE) -C firmware clean

PORT ?= /dev/ttyUSB0
.PHONY: ddr3_test run-ddr3-test

ddr3_test:
	$(MAKE) all APP=ddr3_test

run-ddr3-test: ddr3_test
	python3 tools/upload_uart.py "$(PORT)" program.mem --data-image memory.mem \
		--imem-depth $(IMEM_WORDS) --dmem-depth $(DMEM_WORDS)
