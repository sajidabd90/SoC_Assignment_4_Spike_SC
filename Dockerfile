FROM learnwithexamples/systemc:latest

WORKDIR /

RUN apt-get update -y && apt-get install -y git gcc make g++ device-tree-compiler libboost-regex-dev

# spike build tools and dependencies
RUN apt-get install -y gcc-riscv64-unknown-elf gcc-riscv64-linux-gnu g++-riscv64-linux-gnu

# installing newlib & pk. these are not required for bare metal (see examples in README.md)
RUN git clone --depth 1 https://github.com/riscv/riscv-newlib.git

RUN cd /riscv-newlib && \
    mkdir build && \
    cd build && \
    ../configure --target=riscv64-unknown-elf && \
    make -j$(nproc) && \
    make install

# Check out riscv-pk from mid-2020 (compatible with GCC 9.3 / Binutils 2.34)
RUN git clone https://github.com/riscv/riscv-pk.git && \
    cd /riscv-pk && \
    git checkout $(git rev-list -n 1 --before="2020-06-01" HEAD)

RUN cd /riscv-pk && \
    mkdir build && \
    cd build && \
    export CPATH=/usr/local/riscv64-unknown-elf/include && \
    export LIBRARY_PATH=/usr/local/riscv64-unknown-elf/lib/rv64imafdc/lp64d && \
    ../configure --prefix=/usr/local --host=riscv64-unknown-elf \
      LDFLAGS="-B/usr/local/riscv64-unknown-elf/lib/rv64imafdc/lp64d/" \
      CFLAGS="-nostdlib" && \
    make -j$(nproc) && \
    make install

# Check out riscv-isa-sim (Spike) from the same date so it matches pk's interface
RUN git clone https://github.com/riscv/riscv-isa-sim.git && \
    cd /riscv-isa-sim && \
    git checkout $(git rev-list -n 1 --before="2020-06-01" HEAD)

RUN cd /riscv-isa-sim && \
    mkdir build && \
    cd build && \
    ../configure --prefix=/usr/local && \
    make -j$(nproc) && \
    make install

# pass all commands transparently into container
ENTRYPOINT ["bash", "-lc"]