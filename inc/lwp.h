#ifndef LWP_H
#define LWP_H

#include "champsim.h"
#include <vector>

// Last-Write Predictor (LWP)
class LastWritePredictor {
private:
    static const int NUM_TABLES = 3;
    static const int TABLE_SIZE = 16384; // larger table = fewer collisions
    static const int MAX_COUNTER = 7;   // 3-bit saturating counter for better saturation
    static const int THRESHOLD = 4;     // lower threshold = more recall (catch more last-writes)

    int tables[NUM_TABLES][TABLE_SIZE];

    // Simple Jenkins hash or similar for skewed hashing
    uint32_t hash(uint64_t ip, int table_idx) {
        uint64_t key = ip ^ (table_idx * 0x9E3779B97F4A7C15ULL);
        key ^= (key >> 30);
        key *= 0xBF58476D1CE4E5B9ULL;
        key ^= (key >> 27);
        key *= 0x94D049BB133111EBULL;
        key ^= (key >> 31);
        return key % TABLE_SIZE;
    }

public:
    LastWritePredictor() {
        for (int i = 0; i < NUM_TABLES; ++i) {
            for (int j = 0; j < TABLE_SIZE; ++j) {
                tables[i][j] = 0; // Initialize counters
            }
        }
    }

    // Predict if it's the last write
    bool predict(uint64_t ip) {
        if (ip == 0) return false;

        int sum = 0;
        for (int i = 0; i < NUM_TABLES; ++i) {
            uint32_t idx = hash(ip, i);
            sum += tables[i][idx];
        }
        return sum >= THRESHOLD;
    }

    // Train the predictor
    void train(uint64_t ip, bool was_last_write) {
        if (ip == 0) return;

        for (int i = 0; i < NUM_TABLES; ++i) {
            uint32_t idx = hash(ip, i);
            if (was_last_write) {
                if (tables[i][idx] < MAX_COUNTER) {
                    tables[i][idx]++;
                }
            } else { // It was written again, so this wasn't the last write
                if (tables[i][idx] > 0) {
                    tables[i][idx]--;
                }
            }
        }
    }
};

extern LastWritePredictor lwp;

// Last-Write Buffer (LWB)
struct LWBEntry {
    uint64_t address;
    uint64_t full_addr;
    uint64_t data;
    uint32_t cpu;
    uint64_t instr_id;
    bool valid;
};

class LastWriteBuffer {
public:
    static const int LWB_SIZE = 128; // expanded for higher throughput
    LWBEntry entries[LWB_SIZE];

    LastWriteBuffer() {
        for (int i = 0; i < LWB_SIZE; ++i) {
            entries[i].valid = false;
        }
    }

    bool insert(uint64_t address, uint64_t full_addr, uint64_t data, uint32_t cpu, uint64_t instr_id) {
        for (int i = 0; i < LWB_SIZE; ++i) {
            if (!entries[i].valid) {
                entries[i].address = address;
                entries[i].full_addr = full_addr;
                entries[i].data = data;
                entries[i].cpu = cpu;
                entries[i].instr_id = instr_id;
                entries[i].valid = true;
                return true; // Successfully inserted
            }
        }
        return false; // Buffer full
    }

    bool remove(uint64_t address) {
        for (int i = 0; i < LWB_SIZE; ++i) {
            if (entries[i].valid && entries[i].address == address) {
                entries[i].valid = false;
                return true;
            }
        }
        return false;
    }
    
    int get_occupancy() {
        int count = 0;
        for (int i=0; i<LWB_SIZE; i++) {
            if (entries[i].valid) count++;
        }
        return count;
    }
};

extern LastWriteBuffer lwb;

extern uint64_t lwp_predictions;
extern uint64_t proactive_writebacks;
extern uint64_t lwp_false_positives;

#endif
