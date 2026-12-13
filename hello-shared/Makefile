CROSS_COMPILE ?=
CC     = $(CROSS_COMPILE)gcc
CFLAGS = -Wall -Wextra -O2
# Align segments to 64 KiB so the binaries load on 4K, 16K (Raspberry Pi 5)
# and 64K page-size kernels. Must come after any toolchain-default value.
LDFLAGS = -Wl,-z,max-page-size=65536
BUILD  = build

all: $(BUILD)/hello

$(BUILD):
	mkdir -p $@

# PIC: Position-Independent Code
# A shared library is mapped wherever there is free space in each process that uses it
# So the library's code has to work at any address.
$(BUILD)/message.o: message.c message.h | $(BUILD)
	$(CC) $(CFLAGS) -fPIC -c -o $@ message.c

$(BUILD)/libmessage.so: $(BUILD)/message.o
	$(CC) $(LDFLAGS) -shared -o $@ $^

$(BUILD)/main.o: main.c message.h | $(BUILD)
	$(CC) $(CFLAGS) -c -o $@ main.c

$(BUILD)/hello: $(BUILD)/main.o $(BUILD)/libmessage.so
	$(CC) $(LDFLAGS) -o $@ $(BUILD)/main.o -L$(BUILD) -lmessage -Wl,-rpath,'$$ORIGIN'

clean:
	rm -rf $(BUILD)

.PHONY: all clean
