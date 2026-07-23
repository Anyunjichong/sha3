//=============================================================================
// Module: axi4s_slave
// Description: AXI4-Stream slave interface  (AXI4-Stream 从机接口)
//              Receives message data from upstream master
//              从上游主机接收消息数据，并传递给内部模块
//=============================================================================

module axi4s_slave (
    input  wire        aclk,         // Clock (时钟)
    input  wire        aresetn,      // Active low reset (低电平有效复位)

    // AXI4-Stream slave interface (AXI4-Stream 从机接口)
    input  wire [63:0] s_axis_tdata,   // Data input (数据输入)
    input  wire        s_axis_tvalid,  // Data valid (数据有效)
    output reg         s_axis_tready,  // Ready to accept (准备好接收)
    input  wire        s_axis_tlast,   // Last transfer (最后一拍传输)

    // Internal interface (内部接口)
    output reg  [63:0] msg_data,       // Message data (消息数据)
    output reg         msg_valid,      // Message valid (消息有效)
    input  wire        msg_ready,      // Downstream ready (下游准备好)
    output reg         msg_last,       // Last message flag (最后一拍标志)
    output reg  [2:0]  msg_len         // Valid bytes (0-7) (有效字节数，0-7)
);

    //---------------------------------------------------------------------------
    // Pipeline stage for timing closure
    // 流水线级，用于改善时序收敛
    //---------------------------------------------------------------------------
    reg [63:0] data_reg;    // 数据寄存器
    reg        valid_reg;   // 有效标志寄存器
    reg        last_reg;    // 末尾标志寄存器
    reg        ready_reg;   // 就绪信号寄存器

    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            // 复位：清零所有寄存器
            data_reg  <= 64'h0;
            valid_reg <= 1'b0;
            last_reg  <= 1'b0;
        end else begin
            if (s_axis_tvalid && s_axis_tready) begin
                // 握手成功：锁存输入数据和状态
                data_reg  <= s_axis_tdata;
                valid_reg <= 1'b1;
                last_reg  <= s_axis_tlast;
            end else if (msg_ready) begin
                // 下游已消费数据，清除有效标志
                valid_reg <= 1'b0;
            end
        end
    end

    //---------------------------------------------------------------------------
    // Output assignment (输出赋值)
    //---------------------------------------------------------------------------
    always @(*) begin
        // 将寄存器值直接驱动到输出端口
        msg_data  = data_reg;
        msg_valid = valid_reg;
        msg_last  = last_reg;
        msg_len   = 3'd7;  // Full 64-bit word by default (默认满64位数据)

        // Backpressure: ready when downstream is ready (反压机制：当下游准备好或本地无有效数据时可接收)
        s_axis_tready = msg_ready || !valid_reg;
    end

endmodule
