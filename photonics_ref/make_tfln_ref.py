import lnoi400
lnoi400.PDK.activate()
c = lnoi400.cells.mzm_with_pads()
print(c.name, c.bbox())
out = "lnoi400_mzm_with_pads_ref.gds"
import os; os.makedirs(os.path.dirname(out), exist_ok=True)
c.write_gds(out)
print(out, os.path.getsize(out))
