#include "m68k.h"
#include <stdint.h>
#include <string.h>

enum { RAM_SIZE = 0x1000000, TRACE_SIZE = 8192, EVENT_SIZE = 131072 };
struct event {
    uint32_t address;
    uint32_t value;
    uint32_t size;
    uint32_t pc;
    uint32_t cycle;
};
static uint8_t ram[RAM_SIZE];
static struct event events[EVENT_SIZE];
static uint32_t trace[TRACE_SIZE];
static uint32_t event_count, trace_count, instructions, stop_pc, stop_at, fault;
static int tracing, logging, found_stop, simulate_raster;

unsigned int m68k_read_memory_8(unsigned int address) {
    address &= RAM_SIZE - 1;
    if (simulate_raster && address == 0xdff006)
        return ((unsigned)m68k_cycles_run() / 454u) % 312u & 255u;
    return ram[address];
}

unsigned int m68k_read_memory_16(unsigned int address) {
    return (m68k_read_memory_8(address) << 8) | m68k_read_memory_8(address + 1);
}

unsigned int m68k_read_memory_32(unsigned int address) {
    return (m68k_read_memory_16(address) << 16) | m68k_read_memory_16(address + 2);
}

unsigned int m68k_read_immediate_16(unsigned int address) { return m68k_read_memory_16(address); }
unsigned int m68k_read_immediate_32(unsigned int address) { return m68k_read_memory_32(address); }
unsigned int m68k_read_disassembler_8(unsigned int address) { return m68k_read_memory_8(address); }
unsigned int m68k_read_disassembler_16(unsigned int address) { return m68k_read_memory_16(address); }
unsigned int m68k_read_disassembler_32(unsigned int address) { return m68k_read_memory_32(address); }

static void record(unsigned address, unsigned value, unsigned size) {
    if (logging && ((address >= 0xdff000 && address < 0xdff200) ||
                    (address >= 0xbfd000 && address < 0xbff000))) {
        if (event_count == EVENT_SIZE) {
            fault = 1;
            m68k_end_timeslice();
            return;
        }
        events[event_count++] = (struct event) {
            address, value, size, m68k_get_reg(0, M68K_REG_PPC), (unsigned)m68k_cycles_run()
        };
    }
}

void m68k_write_memory_8(unsigned address, unsigned value) {
    address &= RAM_SIZE - 1;
    ram[address] = value;
    record(address, value & 255, 1);
}

void m68k_write_memory_16(unsigned address, unsigned value) {
    address &= RAM_SIZE - 1;
    ram[address] = value >> 8;
    ram[(address + 1) & (RAM_SIZE - 1)] = value;
    record(address, value & 65535, 2);
}

void m68k_write_memory_32(unsigned address, unsigned value) {
    address &= RAM_SIZE - 1;
    for (unsigned i=0; i<4; i++)
        ram[(address + i) & (RAM_SIZE - 1)] = value >> (24 - 8*i);
    record(address, value, 4);
}

static void hook(void) {
    uint32_t pc = m68k_get_reg(0, M68K_REG_PC);
    if (tracing) trace[trace_count++ % TRACE_SIZE] = pc;
    instructions++;
    if (pc == stop_pc || pc == stop_at) {
        found_stop = 1;
        m68k_end_timeslice();
    }
}

void reset_cpu(void) {
    memset(ram, 0, sizeof(ram));
    m68k_set_cpu_type(M68K_CPU_TYPE_68000);
    m68k_pulse_reset();
    m68k_set_instr_hook_callback(hook);
    stop_pc = stop_at = (uint32_t)-1;
    found_stop = tracing = logging = simulate_raster = 0;
    trace_count = event_count = instructions = fault = 0;
}

uint8_t *get_ram(void) { return ram; }
const struct event *get_events(void) { return events; }
uint32_t get_event_count(void) { return event_count; }
uint32_t get_instruction_count(void) { return instructions; }
uint32_t get_trace_count(void) { return trace_count; }
uint32_t get_trace_entry(uint32_t i) { return trace[i % TRACE_SIZE]; }
uint32_t get_current_register(int reg) { return m68k_get_reg(0, (m68k_register_t)reg); }

int run_cpu(int cycles, uint32_t stop, uint32_t alternate, int trace_mode, int log_mode, int raster) {
    stop_pc = stop;
    stop_at = alternate;
    tracing = trace_mode;
    logging = log_mode;
    simulate_raster = raster;
    found_stop = 0;
    fault = trace_count = event_count = instructions = 0;
    m68k_execute(cycles);
    return fault ? -1 : found_stop;
}
