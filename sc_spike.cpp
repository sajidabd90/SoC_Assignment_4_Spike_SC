#include <systemc.h>
#include <riscv/sim.h>
#include <riscv/mmu.h>
#include <riscv/cachesim.h>
#include <iostream>
#include <vector>
#include <string>

using namespace sc_core;
using namespace std;

SC_MODULE(SpikeISS) {
    sc_event step_event;
    sim_t* sim;
    dcache_sim_t* dcache;
    uint64_t instructions;

    SC_HAS_PROCESS(SpikeISS);

    SpikeISS(sc_module_name name, const char* target_elf)
        : sc_module(name), instructions(0) {
        auto ram = new mem_t(256ULL * 1024 * 1024);
        vector<pair<reg_t, mem_t*>> memory_map = { {DRAM_BASE, ram} };
        vector<string> htif_args = {
            "/usr/local/riscv64-unknown-elf/bin/pk",
            target_elf
        };
        vector<pair<reg_t, abstract_device_t*>> plugins;
        vector<int> hartids = {0};
        debug_module_config_t debug_cfg;

        sim = new sim_t("RV64IMAFDC", "MSU", "vlen:128,elen:64,slen:128",
                        1, false, false,
                        0, 0, reg_t(-1),
                        memory_map, plugins, htif_args, hartids, debug_cfg,
                        nullptr, true, nullptr);

        sim->init_step();

        dcache = new dcache_sim_t("64:8:64");
        dcache->set_log(true);
        sim->get_core(0)->get_mmu()->register_memtracer(dcache);

        SC_THREAD(clock_driver);
        SC_THREAD(iss_step_thread);
        set_stack_size(1024 * 1024);
    }

    ~SpikeISS() {
        delete sim;
        delete dcache;
    }

    // 1 GHz
    void clock_driver() {
        while (!sim->done()) {
            wait(1, SC_NS);
            step_event.notify();
        }
    }

    void iss_step_thread() {
        while (!sim->done()) {
            wait(step_event);
            sim->step(1);
            instructions++;
            if (instructions % 10000000 == 0) {
                cerr << "Progress: " << instructions
                          << " instructions @ " << sc_time_stamp() << "\n";
            }
        }
        cout << "Simulation finished @ " << sc_time_stamp()
                  << " | Retired: " << instructions
                  << " | Exit code: " << sim->exit_code() << "\n";
        sc_stop();
    }
};

int sc_main(int argc, char* argv[]) {
    if (argc < 2) {
        cerr << "Usage: " << argv[0] << " <program.elf>\n";
        return 1;
    }

    SpikeISS iss("spike_iss", argv[1]);
    sc_start();
    return 0;
}