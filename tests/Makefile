CC = clang
CFLAGS = -O2 -fobjc-arc -framework Foundation -I../src
SOURCES = ../src/PHWorld.m ../src/PHMaterial.m ../src/PHNames.m ../src/PHPresets.m ../src/PHTypes.m
HEADERS = $(wildcard ../src/*.h) testutil.h
TOOLS = stability merges moons belt gravity-bench thread-bench predict-bench
BIN = bin

all: $(TOOLS:%=$(BIN)/%)

$(BIN):
	mkdir -p $(BIN)

$(BIN)/%: %.m $(SOURCES) $(HEADERS) | $(BIN)
	$(CC) $(CFLAGS) -o $@ $< $(SOURCES)

run: all
	./run.sh

clean:
	rm -rf $(BIN)
