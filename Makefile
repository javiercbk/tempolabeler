.PHONY: all clean debug release

all: debug 

spa_wrapper.o:
	zig build
	cp zig-out/audio/libspa_wrapper.so audio/linux/libspa_wrapper.so
	rm -rf zig-out/audio

debug: spa_wrapper.o
	odin build . -o:none -debug -out:debug/tempolabeler

release: spa_wrapper.o
	odin build . -o:speed -out:build/tempolabeler

run-debug: debug
	./tempolabeler-debug $(filter-out $@,$(MAKECMDGOALS))

run-release: release
	./tempolabeler $(filter-out $@,$(MAKECMDGOALS))

%::
	@:

clean:
	rm -f spa_wrapper.o tempolabeler* 
	rm -rf zig-out zig-cache
