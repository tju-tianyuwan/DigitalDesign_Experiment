#include "cpp-abi.h"

#include <stdlib.h>
#include <string.h>

namespace {
	const uint32_t kEntryAddress = 0x80000000u;
	const size_t kSegmentCapacity = 0x10000u;

	void close_outputs() {
		golden_trace_close();
		if(log_fp != NULL) {
			fclose(log_fp);
			log_fp = NULL;
		}
	}

	size_t load_segment(const char *path, size_t offset) {
		FILE *file = fopen(path, "rb");
		if(file == NULL) {
			fprintf(stderr, "Cannot open '%s'.\n", path);
			exit(EXIT_FAILURE);
		}

		if(fseek(file, 0, SEEK_END) != 0) {
			fprintf(stderr, "Cannot seek '%s'.\n", path);
			fclose(file);
			exit(EXIT_FAILURE);
		}
		long file_size = ftell(file);
		if(file_size < 0 || static_cast<unsigned long>(file_size) > kSegmentCapacity) {
			fprintf(stderr, "Invalid segment size in '%s'.\n", path);
			fclose(file);
		exit(EXIT_FAILURE);
		}
		if(fseek(file, 0, SEEK_SET) != 0) {
			fprintf(stderr, "Cannot rewind '%s'.\n", path);
			fclose(file);
			exit(EXIT_FAILURE);
		}

		size_t size = static_cast<size_t>(file_size);
		size_t read_size = fread(hw_mem + offset, 1, size, file);
		int close_result = fclose(file);
		if(read_size != size || close_result != 0) {
			fprintf(stderr, "Cannot read '%s'.\n", path);
			exit(EXIT_FAILURE);
		}
		return size;
	}
}

extern "C" {
	FILE *log_fp = NULL;
}

extern "C" void init_monitor(int argc, char *argv[]) {
	if(argc < 2 || argv == NULL || argv[1] == NULL) {
		fprintf(stderr, "Usage: temu <program>\n");
		exit(EXIT_FAILURE);
	}

	log_fp = fopen("log.txt", "w");
	if(log_fp == NULL) {
		fprintf(stderr, "Cannot open 'log.txt'.\n");
		exit(EXIT_FAILURE);
	}
	if(!golden_trace_open("golden_trace.txt")) {
		fprintf(stderr, "Cannot open 'golden_trace.txt'.\n");
		close_outputs();
		exit(EXIT_FAILURE);
	}
	if(atexit(close_outputs) != 0) {
		fprintf(stderr, "Cannot register output cleanup.\n");
		close_outputs();
		exit(EXIT_FAILURE);
	}

	init_regex();
	init_wp_pool();
	printf("Welcome to TEMU!\nThe executable is %s.\nFor help, type \"help\"\n", argv[1]);
}

extern "C" void restart(void) {
	memset(&cpu, 0, sizeof(cpu));
	memset(hw_mem, 0, kSegmentCapacity * 2);
	load_segment("inst.bin", kEntryAddress & 0x7fffffffu);
	load_segment("data.bin", (kEntryAddress + 0x10000u) & 0x7fffffffu);
	cpu.pc = kEntryAddress;
	init_ddr3();
	memset(assembly, 0, sizeof(assembly));
}
