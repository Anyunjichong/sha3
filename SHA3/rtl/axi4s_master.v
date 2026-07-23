//=============================================================================
// Module: axi4s_master
// Description: AXI4-Stream master interface
//              Sends hash result to downstream
// 模块: axi4s_master
// 描述: AXI4-Stream 主接口
//       将哈希运算结果发送至下游模块
//=============================================================================

module axi4s_master (
    input  wire        aclk,         // Clock // 时钟信号
    input  wire        aresetn,      // Active low reset // 低电平有效复位信号

    // AXI4-Stream master interface // AXI4-Stream 主接口
    output reg  [63:0] m_axis_tdata,   // Data output // 数据输出
    output reg         m_axis_tvalid,  // Data valid // 数据有效标志
    input  wire        m_axis_tready,  // Downstream ready // 下游就绪信号
    output reg         m_axis_tlast,   // Last transfer // 最后一次传输标志

    // Internal interface // 内部接口
    input  wire [63:0] hash_data,      // Hash result data // 哈希结果数据
    input  wire        hash_valid,     // Hash data valid // 哈希数据有效标志
    output reg         hash_ready,     // Ready to accept // 准备好接收数据
    input  wire        hash_last       // Last hash word // 最后一个哈希数据字
);

    //---------------------------------------------------------------------------
    // Pipeline stage // 流水线寄存器级
    //---------------------------------------------------------------------------
    reg [63:0] data_reg;   // 数据寄存器
    reg        valid_reg;  // 有效标志寄存器
    reg        last_reg;   // 最后传输标志寄存器

    always @(posedge aclk or negedge aresetn) begin
        if (!aresetn) begin
            // 复位时清零所有寄存器
            data_reg  <= 64'h0;
            valid_reg <= 1'b0;
            last_reg  <= 1'b0;
        end else begin
            if (hash_valid && hash_ready) begin
                // 握手成功，锁存哈希数据及控制信号
                data_reg  <= hash_data;
                valid_reg <= 1'b1;
                last_reg  <= hash_last;
            end else if (m_axis_tready) begin
                // 下游已接收，清除有效标志
                valid_reg <= 1'b0;
            end
        end
    end

    //---------------------------------------------------------------------------
    // Output assignment // 输出赋值
    //---------------------------------------------------------------------------
    always @(*) begin
        // 将寄存器值驱动至 AXI4-Stream 输出端口
        m_axis_tdata  = data_reg;
        m_axis_tvalid = valid_reg;
        m_axis_tlast  = last_reg;

        // Ready when downstream can accept or register is empty
        // 当下游可接收或寄存器为空时，表示准备好接收新数据
        hash_ready = m_axis_tready || !valid_reg;
    end

endmodule
