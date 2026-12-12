`timescale 1ns / 1ps


module Shifter(
    input [1:0] Sh,
    input [4:0] Shamt5,
    input [31:0] ShIn,
    output reg [31:0] ShOut
    );

    // Sh is {ALUControl[3], ALUControl[0]}: 00 sll, 10 srl, 11 sra.
    // 01 would be a rotate, which RISC-V does not have.
    always@(*) begin
        case(Sh)
            2'b00: ShOut = ShIn << Shamt5 ;                 // sll
            2'b10: ShOut = ShIn >> Shamt5 ;                 // srl
            2'b11: ShOut = $signed(ShIn) >>> Shamt5 ;       // sra
            default: ShOut = ShIn ;
        endcase
    end

endmodule
