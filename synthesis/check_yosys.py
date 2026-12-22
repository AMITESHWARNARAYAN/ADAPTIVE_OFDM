import subprocess
import sys

with open("rtl/compute/butterfly_unit.sv") as f:
    text = f.read()

# Test different replacements to see what Yosys accepts
test_sv = text.replace("wire signed [WIDTH-1:0] u_re = in_u.re;", "wire signed [15:0] u_re = in_u[31:16];")
test_sv = test_sv.replace("wire signed [WIDTH-1:0] u_im = in_u.im;", "wire signed [15:0] u_im = in_u[15:0];")
test_sv = test_sv.replace("wire signed [WIDTH-1:0] t_re = in_t.re;", "wire signed [15:0] t_re = in_t[31:16];")
test_sv = test_sv.replace("wire signed [WIDTH-1:0] t_im = in_t.im;", "wire signed [15:0] t_im = in_t[15:0];")

with open("rtl/compute/test_bfly.sv", "w") as f:
    f.write(test_sv)

cmd = 'yosys -p "read_verilog -sv -I rtl/common rtl/compute/test_bfly.sv; prep -top butterfly_unit"'
res = subprocess.run(cmd, shell=True, capture_output=True, text=True)
print("RC:", res.returncode)
if res.returncode == 0:
    print("SUCCESS on butterfly_unit!")
else:
    print("STDERR:", res.stderr[-500:])
    print("STDOUT:", res.stdout[-500:])
