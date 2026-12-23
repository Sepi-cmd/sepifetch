CC ?= cc
CFLAGS ?= -O2

.PHONY: all clean regenerate

all: sepifetch

sepifetch: fetch.sh.c
	$(CC) $(CFLAGS) -o $@ fetch.sh.c

fetch.sh.c: fetch.sh embed.sh
	sh embed.sh fetch.sh > fetch.sh.c

regenerate:
	sh embed.sh fetch.sh > fetch.sh.c

clean:
	rm -f sepifetch fetch.sh.c
