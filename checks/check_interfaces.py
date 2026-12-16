#!/usr/bin/env python3
"""Static port cross-check: every named connection in nce_axi_host_if_top
must exist on the real module definition, and every module input must be
connected. Usage: check_interfaces.py <top> <frontend> <csr_backend>
<command_core> <router> <host_if> (paths to the RTL sources)."""
import re, sys, pathlib
def ports(src):
    m=re.search(r"module\s+\w+\s*(?:#\(.*?\))?\s*\((.*?)\n\);",src,re.S)
    body=re.sub(r"//.*","",m.group(1))
    out={}
    for decl in body.split(","):
        d=decl.strip()
        mm=re.match(r"(input|output|inout)\b.*?\b(\w+)$",d,re.S)
        if mm: out[mm.group(2)]=mm.group(1)
    return out
def conns(src,inst):
    m=re.search(inst+r"\s*\((.*?)\n    \);",src,re.S)
    return re.findall(r"\.(\w+)\s*\(",m.group(1))
top=pathlib.Path(sys.argv[1]).read_text()
mods={"u_axi_frontend":sys.argv[2],"u_csr_backend":sys.argv[3],
      "u_command_core":sys.argv[4],"u_router":sys.argv[5],"u_host_if":sys.argv[6]}
bad=0
for inst,path in mods.items():
    p=ports(pathlib.Path(path).read_text()); c=conns(top,inst)
    unknown=[x for x in c if x not in p]
    unconn=[n for n,d in p.items() if d=="input" and n not in c]
    print(f"{inst}: {len(p)} ports, {len(c)} connections, unknown={unknown}, unconnected_inputs={unconn}")
    bad+=len(unknown)+len(unconn)
print("INTERFACE CHECK", "PASS" if bad==0 else f"FAIL {bad}")
sys.exit(1 if bad else 0)
