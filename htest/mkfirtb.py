"""FIR behavioral testbench: impulse response verifying exact tap coefficients, optional IIR."""
import json
import pathlib
import sys

out = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".").resolve()
out.mkdir(parents=True, exist_ok=True)
cfg = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
label = cfg.get("label", "")
k = cfg.get("knobs") or {}
taps = int(k.get("taps", 8))
iir = bool(k.get("iir", True))

(out / f"Fir{label}Tb.bsv").write_text(f'''package Fir{label}Tb;

import ConfigReg::*;
import RegIf::*;
import Fir::*;

(* synthesize *)
module mkFir{label}Tb(Empty);
  FirIfc#(8, 32, {taps}) dut <- mkFir(FirCfg {{ iir: {str(iir).title()} }});
  Reg#(Bit#(8)) step <- mkConfigReg(0);
  Reg#(Bool) bad <- mkReg(False);
  Reg#(Bool) irqObs <- mkConfigReg(False);

  rule obs_irq;
    irqObs <= dut.irq;
  endrule

  rule run;
    Bool failNow = False;
    case (step)
      0: noAction;
      1: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h00, write: True, wdata: 32'h3, wstrb: 4'hF }});
      end
      2: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h04, write: True, wdata: 32'd0, wstrb: 4'hF }});
      end
      3: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h08, write: True, wdata: 32'd3, wstrb: 4'hF }}); // h[0]=3
      end
      4: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h04, write: True, wdata: 32'd1, wstrb: 4'hF }});
      end
      5: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h08, write: True, wdata: 32'd5, wstrb: 4'hF }}); // h[1]=5
      end
      6: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h0C, write: True, wdata: 32'd10, wstrb: 4'hF }}); // x[0]=10 -> 30
      end
      9: begin
        let yo <- dut.regs.access(RegReq {{ addr: 8'h14, write: False, wdata: 0, wstrb: 4'hF }});
        if (!irqObs || yo.rdata != 32'd30) begin $display("FAIL fir0=%0d irq=%b", yo.rdata, irqObs); failNow = True; end
      end
      10: begin
        let _ <- dut.regs.access(RegReq {{ addr: 8'h0C, write: True, wdata: 32'd1, wstrb: 4'hF }}); // x[1]=1 -> 3*1 + 5*10 = 53
      end
      13: begin
        let yo <- dut.regs.access(RegReq {{ addr: 8'h14, write: False, wdata: 0, wstrb: 4'hF }});
        if (yo.rdata != 32'd53) begin $display("FAIL fir1=%0d", yo.rdata); failNow = True; end
      end
      default: if (step >= 15) begin
        if (bad || failNow) $finish(1);
        else begin $display("PASS FirTb"); $finish(0); end
      end
    endcase
    if (failNow) bad <= True;
    step <= step + 1;
  endrule
endmodule

endpackage
''', encoding="utf-8")
