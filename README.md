# SoC Crossbar (interconnect)

A 2-master, 4-slave AXI4-Lite interconnect: fixed-priority arbitration
on independent write and read channels, address-range decoding to route
each master's transaction to the right slave, and a synthesized error
response for any address that lands outside all four windows.

## Tech stack

| Layer | Tool |
|---|---|
| HDL | Verilog (IEEE 1364-2005) |
| Simulation | Icarus Verilog (`iverilog` / `vvp`) |
| Waveform viewing | GTKWave |
| Synthesis / netlist extraction | Yosys (`write_json`) |
| Circuit diagrams | [netlistsvg](https://github.com/nturley/netlistsvg) |

## Background

Once an SoC has more than one bus master (a CPU, a DMA engine) and more
than one addressable peripheral, something has to decide, cycle by
cycle, which master's transaction actually reaches the shared wires, and
which slave a given address belongs to. That "something" is an
interconnect, and the design space for it runs from a simple shared bus
with fixed-priority arbitration (what this module implements) all the
way to packet-switched, buffered on-chip networks built for dozens of
cores — the point where classical bus-based thinking gives way to
network-on-chip research proper, since a shared bus's arbitration and
wire fan-out both stop scaling once there are enough masters and slaves
on it [1]. AXI4-Lite (see `core_axi_adapter`'s README) is the protocol
every port on this crossbar speaks, and ARM's own AMBA specification
already anticipates exactly this shape of interconnect as one of the
protocol's primary use cases [2].

For a small SoC with a handful of masters and slaves, a full
packet-switched fabric is unnecessary complexity — fixed-priority
arbitration plus address decoding is enough to guarantee correctness
(every request eventually gets served, every address goes to exactly
one place) without the buffering, routing tables, or virtual-channel
machinery a larger network would need.

## Architecture

This module has no internal sub-modules of its own to show as an
architecture-level box diagram — it is a single block whose write and
read paths are independent enough to be worth diagramming separately.
Both are generated directly from the RTL (Yosys `write_json` +
[netlistsvg](https://github.com/nturley/netlistsvg)), selected down to
just the logic that actually feeds each channel's outputs:

**Write-address/data/response arbitration and routing:**

![soc_crossbar write-channel logic](docs/images/soc_crossbar_write.svg)

**Read-address/data arbitration and routing:**

![soc_crossbar read-channel logic](docs/images/soc_crossbar_read.svg)

## Masters and slaves

| Master | Role |
|---|---|
| M0 | Fixed-priority master. Gets first claim on the bus every arbitration cycle it is requesting. |
| M1 | Gets the bus only on a cycle M0 is not requesting. |

| Slave | Address range | Window size |
|---|---|---|
| S0 | `0x0000`–`0x0FFF` | 4 KB, 256-byte register window forwarded |
| S1 | `0x1000`–`0x1FFF` | 4 KB, 256-byte register window forwarded |
| S2 | `0x2000`–`0x2FFF` | 4 KB, 256-byte register window forwarded |
| S3 | `0x3000`–`0x3FFF` | 4 KB, 256-byte register window forwarded |
| — | `0x4000`+ | Unmapped — synthesized `SLVERR` on both channels |

## Arbitration logic

Fixed priority (M0 over M1), independent write and read channels, grant
held for the full duration of a transaction — no preemption and no
re-arbitration mid-transaction. In register-transfer terms: each channel
has a small "who owns the bus right now" state element that only updates
when the current transaction's handshake completes, and the
address-decode logic is a plain range comparison against each slave's
base address, computed combinationally and independently on both
channels so a write and a read to different slaves can be in flight
(logically) at once.

## Verified

`tb/tb_soc_crossbar.v` runs two independent AXI4-Lite master models
against four behavioral slave stubs, one per address window:

- Every master reaches every slave it should, through the correct
  address window, write followed by read-back.
- An unmapped address gets `SLVERR` promptly rather than a hang.
- M0 and M1 assert a write request in the same cycle; M0 is confirmed
  granted first (M1's request is provably not yet accepted at that
  instant), and a final read confirms both writes landed, in the right
  order.

```bash
iverilog -g2005 -o sim/tb.vvp \
    rtl/soc_crossbar.v \
    ../core_axi_adapter/tb/axi4l_behavioral_slave.v \
    tb/tb_soc_crossbar.v
vvp sim/tb.vvp
# TB_SOC_CROSSBAR: PASS (0 errors)
```

### Proof of execution

GTKWave capture of the run above — `wr_sel`/`rd_sel` showing the grant
rotating between masters, and `s0_awvalid`/`s1_awvalid`/`s2_awvalid`
showing each master's write landing at the correct decoded slave:

![soc_crossbar simulation waveform](screenshot/soc_crossbar_waveform.png)

Full-resolution waveform: [`docs/images/gtkwave_output.pdf`](docs/images/gtkwave_output.pdf).

Circuit diagram regeneration commands: `docs/NETLIST_DIAGRAMS.md`.

## What's out of scope

No burst support (AXI4-Lite has none by definition). Fixed at 2 masters
and 4 slaves rather than a generic parameterized N×M crossbar — a fully
generic version is a larger, separately-justified verification effort.
Only 256 bytes of register space reachable per slave window, which is
sufficient for CSR-style peripherals but not for a block needing a wider
address footprint.

## References

1. L. Benini and G. De Micheli, "Networks on Chips: A New SoC Paradigm,"
   *IEEE Computer*, vol. 35, no. 1, pp. 70–78, 2002.
2. ARM Limited, *AMBA AXI and ACE Protocol Specification*, ARM IHI 0022.
