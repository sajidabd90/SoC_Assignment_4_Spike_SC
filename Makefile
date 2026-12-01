TARGET = out

IDIR = .
SDIR = .
ODIR = .

SRC = $(wildcard $(SDIR)/*.cpp)
OBJ = $(SRC:$(SDIR)/%.cpp=$(ODIR)/%.o)

CXX       = g++
SCPATH    = /usr/local/systemc-2.3.3
SPIKEPATH = /riscv-isa-sim

CXXFLAGS  = -std=c++14 -g -O2 -Wall
CXXFLAGS += -I$(IDIR) -Iinclude
CXXFLAGS += -I$(SCPATH)/include
CXXFLAGS += -I$(SPIKEPATH) -I$(SPIKEPATH)/build -I$(SPIKEPATH)/riscv \
            -I$(SPIKEPATH)/fesvr -I$(SPIKEPATH)/softfloat -I$(SPIKEPATH)/disasm

SPIKE_LIBS := $(wildcard $(SPIKEPATH)/*.a $(SPIKEPATH)/build/*.a)
ifeq ($(strip $(SPIKE_LIBS)),)
    SPIKE_LIBS := $(wildcard /usr/local/lib/*.a)
endif

LDFLAGS = -L. -L$(SCPATH)/lib-linux64 -Wl,-rpath,$(SCPATH)/lib-linux64
LIBS    = -lsystemc -Wl,--start-group $(SPIKE_LIBS) -Wl,--end-group -lm -lpthread -ldl

$(TARGET): $(OBJ)
	$(CXX) $(LDFLAGS) $^ $(LIBS) -o $@

$(ODIR)/%.o: $(SDIR)/%.cpp
	$(CXX) $(CXXFLAGS) -c $< -o $@

clean:
	$(RM) $(OBJ) $(TARGET)