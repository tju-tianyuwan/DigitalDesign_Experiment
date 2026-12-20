include loongarch_sc/src/Makefile.testcase

.PHONY: run clean

ifndef INCLUDE_DIR
INCLUDE_DIR := ./temu/include
endif
ifndef SRC_DIR
SRC_DIR := ./temu/src
endif
ifndef BUILD_DIR
BUILD_DIR := build/
endif
DEBUG := false

# Compilation flags
CC := gcc
CXX := g++
CFLAGS := -I$(INCLUDE_DIR) -I$(INCLUDE_DIR)/cpu -I$(INCLUDE_DIR)/memory -I$(INCLUDE_DIR)/monitor -Wall -Werror -std=gnu11
CXXFLAGS := -I$(INCLUDE_DIR) -I$(INCLUDE_DIR)/cpu -I$(INCLUDE_DIR)/memory -I$(INCLUDE_DIR)/monitor -Wall -Werror -std=c++11
LDFLAGS := -lreadline

# Compile the C++ replacements instead of their original C entry points.
C_SRCS := $(wildcard $(SRC_DIR)/*.c) $(wildcard $(SRC_DIR)/memory/*.c) $(wildcard $(SRC_DIR)/cpu/*.c) $(wildcard $(SRC_DIR)/monitor/*.c)
C_SRCS := $(filter-out $(SRC_DIR)/cpu/exec.c $(SRC_DIR)/monitor/cpu-exec.c $(SRC_DIR)/monitor/monitor.c,$(C_SRCS))
CPP_SRCS := $(wildcard $(SRC_DIR)/*.cpp) $(wildcard $(SRC_DIR)/memory/*.cpp) $(wildcard $(SRC_DIR)/cpu/*.cpp) $(wildcard $(SRC_DIR)/monitor/*.cpp)
C_OBJS := $(patsubst $(SRC_DIR)/%.c,$(BUILD_DIR)obj/c/%.o,$(C_SRCS))
CPP_OBJS := $(patsubst $(SRC_DIR)/%.cpp,$(BUILD_DIR)obj/cpp/%.o,$(CPP_SRCS))
OBJS := $(C_OBJS) $(CPP_OBJS)

TEMU_TARGET := temu

ifeq ($(DEBUG), true)
CFLAGS += -g
CXXFLAGS += -g
endif

export	INCLUDE_DIR
export	SRC_DIR
export	BUILD_DIR

# ********************
# Rules of Compilation
# ********************

$(BUILD_DIR)$(TEMU_TARGET): $(OBJS)
	@mkdir -p $(BUILD_DIR)
	$(CXX) -o $@ $(OBJS) $(LDFLAGS)

$(BUILD_DIR)obj/c/%.o: $(SRC_DIR)/%.c
	@mkdir -p $(@D)
	$(CC) $(CFLAGS) -c -o $@ $<

$(BUILD_DIR)obj/cpp/%.o: $(SRC_DIR)/%.cpp
	@mkdir -p $(@D)
	$(CXX) $(CXXFLAGS) -c -o $@ $<

run: $(BUILD_DIR)$(TEMU_TARGET)
	@./$(BUILD_DIR)$(TEMU_TARGET) $(USER_PROGRAM)

clean-temu:
	rm -f -r $(BUILD_DIR)

clean:
	rm -f -r $(BUILD_DIR)
	rm -f -r ./loongarch_sc/build
	rm -f log.txt
	rm -f *.bin

