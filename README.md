## Step-by-Step Reproduction From Scratch

### This was my layout. The makefiles are made with these in mind. If yours are different, please change the makefile accordingly

* **Spike source & build:** `/riscv-isa-sim` and `/riscv-isa-sim/build`
* **RISC-V Proxy Kernel (`pk`):** `/usr/local/riscv64-unknown-elf/bin/pk`
* **SystemC 2.3.3:** `/usr/local/systemc-2.3.3`
* **Workspace & Makefile:** `/home/soc/soc_prac/Makefile`
* **MESS Benchmark:** `/home/soc/soc_prac/Mess-benchmark`

---
### All command line arguments assume the file structure above. Please adjust accordingly.
### Alternatively, you can skip to Step 4 to just run the benchmark with provided final files.
### Step 1: Compile the MESS `ptr_chase` Benchmark for RISC-V

1. Navigate to `src/ptr_chase` and generate `array.dat` on the host (generated file already provided):

```bash
cd /home/soc/soc_prac/Mess-benchmark/CPU/Actual-hardware/RISC-V/SiFive-HiFive-Unmatched-FU740/src/ptr_chase
# Build and run host array generator (creates 1 MB array.dat: 16384 elems x 64B)
g++ -O3 arraygen.c -o arraygen
./arraygen
```

2. Patch `ptr_chase.c` into `ptr_chase_spike.c` (patched file already provided.) Removed `perf` syscalls and replaced timing with RISC-V `rdcycle` / `rdinstret` CSR reads:


3. Cross-compile statically for RISC-V and verify on standalone `spike pk`:

```bash
riscv64-linux-gnu-g++ -x c++ -O0 -static -DARRAY_ELEMS=16384 -DITERS=10000 \
  -o ptr_chase_spike ptr_chase_spike.c
spike pk ./ptr_chase_spike
```

**Expected Output:**

```text
bbl loader
cycles: 80075839 insts: 80075843
Done walking!
```
---

### Step 2: Patch Spike (`riscv-isa-sim`) for Single-Stepping & Miss Logging 
### If you do not want to patch, the built and compiled libriscv.a file has been provided. place it in either "/usr/local/lib/libriscv.a" or "/riscv-isa-sim/build/libriscv.a" or wherever your $RISCV/lib is. Then skip to step 3.

1. **Exposed `sim_t::step()` and add `sim_t::init_step()` in `/riscv-isa-sim/riscv/sim.h`:**
   Opened `/riscv-isa-sim/riscv/sim.h`, moved `void step(size_t n);` from `private:` to `public:`, and added `init_step()` and `caller`:

```cpp
public:
  void step(size_t n);
  void init_step();
  context_t* caller = nullptr;
```

2. **Implement `init_step()` and update `idle()` in `/riscv-isa-sim/riscv/sim.cc`:**
   Right below `int sim_t::run()` , added:

```cpp
void htif_thread_main(void* arg)
{
  sim_t* sim = (sim_t*)arg;
  sim->htif_t::run();
  if (sim->caller)
    sim->caller->switch_to();
}

void sim_t::init_step()
{
  caller = context_t::current();
  host = new context_t;
  host->init(htif_thread_main, this);
  host->switch_to();
}
```
Updated `sim_t::idle()` in `/riscv-isa-sim/riscv/sim.cc` so HTIF yields back to `caller`:

```cpp
void sim_t::idle()
{
  if (caller)
    caller->switch_to();
  else
    target.switch_to();
}
```

Basically without changing context, it never handed control back to SystemC after each step. 

3. **Log SystemC timestamps on cache misses in `/riscv-isa-sim/riscv/cachesim.cc`:**
   At the top of `/riscv-isa-sim/riscv/cachesim.cc`, included SystemC:

Inside `cache_sim_t::access(uint64_t addr, size_t bytes, bool store)`, updated the `if (log)` block

```cpp
store ? write_misses++ : read_misses++;
if (log)
{
  std::cout << "[CACHE_MISS] "
            << sc_core::sc_time_stamp().to_seconds() * 1e9 << " ns "
            << name << " " << (store ? "W" : "R")
            << " 0x" << std::hex << addr << std::dec << "\n";
}
```

4. **Check out the configured `/riscv-isa-sim/build/Makefile` and rebuild `libriscv.a`:**

```bash
make -C /riscv-isa-sim/build libriscv.a -j$(nproc)
```

---

### Step 3: Build the 1 GHz SystemC Wrapper (`sc_spike.cpp`)

1. Checkout the provided makefile. The directories for all the includes and libs are there, but ensure they're matching to your system. 

2. Check out the SystemC source file `/home/soc/soc_prac/sc_spike.cpp` (and remove any other `.cpp` files in that folder)

3. Compile `./out` and copy it into `src/ptr_chase/`:

```bash
cd /home/soc/soc_prac
make
cp out /home/soc/soc_prac/Mess-benchmark/CPU/Actual-hardware/RISC-V/SiFive-HiFive-Unmatched-FU740/src/ptr_chase/
```

---

### Step 4: Run the 1 GHz Simulation & Extract Miss Timestamps

Run `./out` from inside `src/ptr_chase/` (so `ptr_chase_spike` finds `array.dat`), tee stdout to `sim.log`, and extract the nanosecond timestamps with `awk`:

```bash
cd /home/soc/soc_prac/Mess-benchmark/CPU/Actual-hardware/RISC-V/SiFive-HiFive-Unmatched-FU740/src/ptr_chase
./out ./ptr_chase_spike | tee sim.log \\ I like to pipe it to tee because the terminal looks busy. >> to sim.log and tail -20 sim.log keeps the terminal clean while showing the final stats, as an alternative.
awk '/^\[CACHE_MISS\]/ {print $2}' sim.log > miss_times_ns.txt
```

**Expected Cache Summary at the End of `sim.log`:**

```text
Done walking!
Simulation finished @ 85725 us | Retired: 85725000 | Exit code: 0
Info: /OSCI/SystemC: Simulation stopped by user.
D$ Bytes Read:             331308510
D$ Bytes Written:            6399186
D$ Read Accesses:           41566613
D$ Write Accesses:            851424
D$ Read Misses:             40004019
D$ Write Misses:               35216
D$ Writebacks:                 36113
D$ Miss Rate:                94.392%
```

---

### Step 5: Plot & Interpret the Inter-Cache-Miss Histogram. A sample python file has been provided as well as the graph.

 **How I read the Results:**

* **94.392% L1D Miss Rate (40,004,019 read misses out of 41,566,613 reads):** The 1 MB `ptr_chase` array is 32x larger than the 32 KB L1 data cache (sets: ways: line structure in SPIKE dcache object `64:8:64`), causing ~96.9% of random pointer hops to miss. I mean, it's a pointer chasing workload. The goal is to keep them chasing.
* **Primary Peak at 2 ns (~97% of intervals):** Each unrolled pointer-chase step in `loop.h` executes 2 RISC-V instructions (2 ns at 1 GHz). Assuming CPI = 1, that means with almost 95% misses, every loop is going to miss.
* **Secondary Quantized Peaks (4 ns, 6 ns, 8 ns, 10 ns, ...):** Roughly $32\text{ KB} / 1\text{ MB} = 3.125\%$ of hops hit in L1D by chance; whenever $k$ consecutive hops hit, the inter-miss interval stretches to $2(k + 1)$ ns.
* **Tail Outliers (~100 ns and above):** Caused by `pk` syscall traps and initial `fread` loading of `array.dat` before the pointer-chasing loop begins. Alternatively, I could have use NOP and HINT instructions in SPIKE (slti.h) to gate the logging around a ROI. I did this assignment before I learned of this. This was implemented in the project. However, compared to the sheer volume of cache misses, pk syscalls is quite negligible.
