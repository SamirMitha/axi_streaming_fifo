# AXI4-Stream FIFO Adapter

This directory contains a hardware wrapper that converts a standard Synchronous FIFO into an AXI4-Stream compatible FIFO, complete with a cocotb testbench to verify its behavior.

## What is AXI4-Stream?
AXI4-Stream (often just called AXI Streaming) is a standard point-to-point interface designed by ARM (part of the AMBA specification). It is heavily used by Xilinx, Intel, and others for moving high-speed data between IP cores.

Unlike memory-mapped AXI, which uses addresses to read and write specific locations, AXI4-Stream is purely for continuous data flows (like video, audio, or network packets) where data just needs to get from point A to point B in order.

### The Handshake Rules
The entire protocol revolves around a very simple, two-wire handshake: **Valid** and **Ready**.

For a transfer to occur, **both** signals must be `1` (High) on the rising edge of the clock:
*   `tvalid`: Driven by the **Source (Master)**. It means "I have valid data on the `tdata` lines right now."
*   `tready`: Driven by the **Destination (Slave)**. It means "I have space and I am ready to accept data right now."

**Important Rules:**
1.  Once a Master asserts `tvalid`, it **cannot** de-assert it until the Slave answers with `tready`. It must hold the data steady.
2.  A Slave is allowed to change `tready` whenever it wants (e.g., if its internal buffers get full).
3.  A Master cannot wait for `tready` before asserting `tvalid` (to prevent deadlocks).
4.  Data is only transferred on the exact clock edge where `tvalid == 1` AND `tready == 1`.

## How this Adapter Works (`axis_fifo.v`)

This adapter wraps around standard `fifo.v` logic to provide two interfaces:
1.  **S_AXIS (Slave Phase):** Acts as the destination taking data in. It drives `s_axis_tready` High as long as the internal FIFO is not full.
2.  **M_AXIS (Master Phase):** Acts as the source sending data out. It drives `m_axis_tvalid` High whenever the internal FIFO is not empty.

### The "FWFT" Challenge
A standard FIFO has a 1-cycle read latency: you assert `rd_en`, and on the *next* clock cycle, the data appears.

AXI4-Stream requires a **First-Word-Fall-Through (FWFT)** setup. This means the data must already be sitting on the output pins *before* the Slave asserts `tready`, so that both logic signals can evaluate to `1` on the same cycle. The adapter logic handles this by pre-fetching data from the standard FIFO into an output buffer so it's instantly ready when requested.

## Running the Testbench (`test_axis_fifo.py`)

The verification uses Cocotb (Python) to drive the Verilator simulation.

### What the test does:
1.  **Source Driver:** Generates 100 random numbers and pushes them into the FIFO's `s_axis`. It occasionally throws in random "bubbles" (cycles where it temporarily drops `tvalid` to 0) to simulate a choppy data source.
2.  **Sink Monitor:** Listens on the `m_axis`. Crucially, it only asserts `tready` about 70% of the time. This realistically simulates "backpressure" where the receiving hardware occasionally needs to pause the stream.
3.  **Scoreboard:** Ensures that all 100 integers that went into the source came out of the sink, in the exact same order, without dropping or duplicating any values during the random stalls.

### How to Run
Ensure your Python virtual environment with Cocotb is active, then run:
```bash
make test_axis
```

This will run the simulation and generate a waveform file at `sim_build/AXITest.vcd` which you can view with GTKWave.
