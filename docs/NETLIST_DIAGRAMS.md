# Regenerating the circuit diagrams

Run from this repository's root. Requires Yosys and
[netlistsvg](https://github.com/nturley/netlistsvg) (`npm install -g netlistsvg`).

No sub-modules of its own, so both diagrams are a functional split by
output signal (`%ci*` traces backward from each output group to just
the logic that drives it) rather than an architecture view.

```bash
mkdir -p docs/images

# write-channel arbitration + routing
yosys -p "
read_verilog rtl/soc_crossbar.v
hierarchy -top soc_crossbar
proc
opt_clean
select -set grp soc_crossbar/m0_awready soc_crossbar/m0_wready soc_crossbar/m0_bresp soc_crossbar/m0_bvalid soc_crossbar/m1_awready soc_crossbar/m1_wready soc_crossbar/m1_bresp soc_crossbar/m1_bvalid soc_crossbar/s0_awaddr soc_crossbar/s0_awvalid soc_crossbar/s0_wdata soc_crossbar/s0_wstrb soc_crossbar/s0_wvalid soc_crossbar/s0_bready soc_crossbar/s1_awaddr soc_crossbar/s1_awvalid soc_crossbar/s1_wdata soc_crossbar/s1_wstrb soc_crossbar/s1_wvalid soc_crossbar/s1_bready soc_crossbar/s2_awaddr soc_crossbar/s2_awvalid soc_crossbar/s2_wdata soc_crossbar/s2_wstrb soc_crossbar/s2_wvalid soc_crossbar/s2_bready soc_crossbar/s3_awaddr soc_crossbar/s3_awvalid soc_crossbar/s3_wdata soc_crossbar/s3_wstrb soc_crossbar/s3_wvalid soc_crossbar/s3_bready %ci*
select soc_crossbar/* @grp %d
delete
select soc_crossbar
write_json -selected docs/images/soc_crossbar_write.json
"
netlistsvg docs/images/soc_crossbar_write.json -o docs/images/soc_crossbar_write.svg

# read-channel arbitration + routing
yosys -p "
read_verilog rtl/soc_crossbar.v
hierarchy -top soc_crossbar
proc
opt_clean
select -set grp soc_crossbar/m0_arready soc_crossbar/m0_rdata soc_crossbar/m0_rresp soc_crossbar/m0_rvalid soc_crossbar/m1_arready soc_crossbar/m1_rdata soc_crossbar/m1_rresp soc_crossbar/m1_rvalid soc_crossbar/s0_araddr soc_crossbar/s0_arvalid soc_crossbar/s0_rready soc_crossbar/s1_araddr soc_crossbar/s1_arvalid soc_crossbar/s1_rready soc_crossbar/s2_araddr soc_crossbar/s2_arvalid soc_crossbar/s2_rready soc_crossbar/s3_araddr soc_crossbar/s3_arvalid soc_crossbar/s3_rready %ci*
select soc_crossbar/* @grp %d
delete
select soc_crossbar
write_json -selected docs/images/soc_crossbar_read.json
"
netlistsvg docs/images/soc_crossbar_read.json -o docs/images/soc_crossbar_read.svg
```

White-background fix, if you regenerate from scratch:

```bash
python3 -c "
import re
for f in ['docs/images/soc_crossbar_write.svg', 'docs/images/soc_crossbar_read.svg']:
    c = open(f).read()
    m = re.search(r'(<svg\b[^>]*>)', c)
    open(f, 'w').write(c[:m.end()] + '\n  <rect x=\"0\" y=\"0\" width=\"100%\" height=\"100%\" fill=\"#ffffff\"/>' + c[m.end():])
"
```
