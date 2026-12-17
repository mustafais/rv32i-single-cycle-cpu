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
