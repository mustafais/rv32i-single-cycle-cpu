#ifndef FIRMWARE_COMMON_MMIO_H
#define FIRMWARE_COMMON_MMIO_H

#define MMIO32(address) (*(volatile unsigned int *)(address))

#endif
