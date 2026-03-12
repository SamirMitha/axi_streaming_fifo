import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer
from cocotb.queue import Queue
import random

class AxisDriver:
    def __init__(self, dut, name, clock):
        self.dut = dut
        self.name = name
        self.clock = clock
        self._valid = getattr(dut, f"{name}_tvalid")
        self._ready = getattr(dut, f"{name}_tready")
        self._data  = getattr(dut, f"{name}_tdata")
        self.queue = Queue()
        
    async def _driver_send(self):
        """Drives S_AXIS"""
        self._valid.value = 0
        self._data.value = 0
        
        while True:
            # Wait for data in queue
            val = await self.queue.get()
            
            self._valid.value = 1
            self._data.value = val
            
            while True:
                await RisingEdge(self.clock)
                if self._ready.value == 1:
                    break
            
            # Transaction done
            self._valid.value = 0
            
            # Add random bubbles (idle cycles)
            if random.random() < 0.2:
                for _ in range(random.randint(1, 4)):
                    await RisingEdge(self.clock)

    async def send(self, data):
        await self.queue.put(data)

    def start(self):
        cocotb.start_soon(self._driver_send())


class AxisMonitor:
    def __init__(self, dut, name, clock):
        self.dut = dut
        self.name = name
        self.clock = clock
        self._valid = getattr(dut, f"{name}_tvalid")
        self._ready = getattr(dut, f"{name}_tready")
        self._data  = getattr(dut, f"{name}_tdata")
        self.received = []
        
    async def _monitor_recv(self):
        """Monitors M_AXIS and drives TREADY randomly"""
        self._ready.value = 0
        
        while True:
            await RisingEdge(self.clock)
            
            # Randomly assert TREADY to simulate backpressure
            # 70% chance of being ready
            is_ready = random.random() < 0.7
            self._ready.value = 1 if is_ready else 0
            
            # Capture if Valid and Ready matched at the Rising Edge
            # Check values *before* the edge logic implies capture *at* the edge
            if self._valid.value == 1 and self._ready.value == 1:
                self.received.append(int(self._data.value))

    def start(self):
        cocotb.start_soon(self._monitor_recv())


@cocotb.test()
async def test_axis_fifo_throughput(dut):
    """Verify data integrity through the AXI FIFO"""
    
    # Clock
    cocotb.start_soon(Clock(dut.clk, 10, units="ns").start())
    
    # Reset
    dut.rst_n.value = 0
    await Timer(20, units="ns")
    dut.rst_n.value = 1
    await RisingEdge(dut.clk)

    cocotb.start_soon(cocotb.triggers.Timer(1, units="ns")) # Workaround to force dump creation early.

    
    # Setup Drivers/Monitors
    source = AxisDriver(dut, "s_axis", dut.clk)
    sink = AxisMonitor(dut, "m_axis", dut.clk)
    
    source.start()
    sink.start()
    
    # Generate Data
    input_data = [random.randint(0, 255) for _ in range(100)]
    
    # Send Data
    for d in input_data:
        await source.send(d)
        
    # Wait for completion
    # Timeout if it takes too long
    for _ in range(1000):
        if len(sink.received) == len(input_data):
            break
        await RisingEdge(dut.clk)
        
    # Verification
    assert len(sink.received) == len(input_data), f"Lost data! Sent {len(input_data)}, Got {len(sink.received)}"
    assert sink.received == input_data, "Data mismatch!"
    
    print("AXI Stream Test Passed!")
