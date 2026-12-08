package Fir;

import Vector::*;
import ConfigReg::*;
import RegIf::*;
import FirRegs::*;

typedef struct {
  Bool iir;
} FirCfg;

interface FirIfc#(numeric type aw, numeric type dw, numeric type taps);
  interface RegIf#(aw, dw) regs;
  (* always_ready *) method Bool irq;
endinterface

module mkFir#(FirCfg cfg)(FirIfc#(aw, dw, taps))
    provisos (Mul#(TDiv#(dw, 8), 8, dw), Add#(_a, 8, aw), Add#(_w0, 32, dw));

  FirRegsIfc#(aw, dw) r <- mkFirRegs;

  Integer nTaps = valueOf(taps);
  Vector#(taps, Reg#(Int#(32))) coef  <- replicateM(mkConfigReg(0));
  Vector#(taps, Reg#(Int#(32))) delay <- replicateM(mkConfigReg(0));
  Reg#(Int#(32)) yR     <- mkConfigReg(0);
  Reg#(Bit#(8))  cntR   <- mkConfigReg(0);
  Reg#(Bool)     doneR  <- mkConfigReg(False);

  Reg#(Bool)     smpP[2] <- mkCReg(2, False);
  Reg#(Int#(32)) smpV[2] <- mkCReg(2, 0);

  (* no_implicit_conditions, fire_when_enabled *)
  rule drive_regs;
    Bit#(16) nt16 = fromInteger(nTaps);
    r.arch_id_in(32'h0600_0072);
    r.cap_in({ 15'b0, pack(cfg.iir), nt16 });
    r.version_in(32'h0001_0000);
    r.y_out_in(pack(yR));
    r.sts_in({ 16'b0, cntR, 7'b0, pack(doneR) });
  endrule

  rule step_fir;
    if (r.ctrl[3] == 1'b1) begin
      for (Integer i = 0; i < nTaps; i = i + 1) delay[i] <= 0;
      yR <= 0; cntR <= 0; doneR <= False;
    end else if (smpP[0]) begin
      smpP[0] <= False;
      Int#(32) x0 = smpV[0];
      Int#(32) acc = x0 * coef[0];
      for (Integer i = 1; i < nTaps; i = i + 1)
        acc = acc + delay[i - 1] * coef[i];
      if (cfg.iir && r.ctrl[2] == 1'b1) begin
        Int#(32) a1 = unpack(r.iir_a1);
        acc = acc + ((yR * a1) >> 8);
      end
      delay[0] <= x0;
      for (Integer i = 1; i < nTaps; i = i + 1) delay[i] <= delay[i - 1];
      yR    <= acc;
      cntR  <= cntR + 1;
      doneR <= True;
    end
  endrule

  interface RegIf regs;
    method ActionValue#(RegRsp#(dw)) access(RegReq#(aw, dw) req);
      Bit#(8) a = truncate(req.addr);
      if (req.write && r.ctrl[0] == 1'b1) begin
        Bit#(32) v = truncate(req.wdata);
        if (a == 8'h08) begin
          for (Integer i = 0; i < nTaps; i = i + 1)
            if (r.tap_idx == fromInteger(i)) coef[i] <= unpack(v);
        end else if (a == 8'h0C) begin
          smpP[1] <= True;
          smpV[1] <= unpack(v);
        end
      end
      let rsp <- r.regs.access(req);
      return rsp;
    endmethod
  endinterface

  method Bool irq = doneR && (r.ctrl[1] == 1'b1);
endmodule

endpackage
