CC ?= cc
CFLAGS ?= -O2
SHELLC ?= shellc

.PHONY: all clean regenerate

all: sepifetch

sepifetch: fetch.sh.c
	$(CC) $(CFLAGS) -s -o $@ fetch.sh.c

# Regenerate the C wrapper from fetch.sh (requires shellc in PATH).
# Source: https://github.com/chenzhch/shellc
regenerate:
	$(SHELLC) sh fetch.sh -t

clean:
	rm -f sepifetch
