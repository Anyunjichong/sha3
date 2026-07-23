//=============================================================================
// Module: sha3_ctrl
// Description: SHA3 top-level control FSM
//              Manages overall SHA3 operation flow
// 中文描述: SHA3 顶层控制有限状态机 (FSM)
//           管理 SHA3 整体操作流程，包括填充、吸收、挤出等阶段
//=============================================================================

module sha3_ctrl (
    input  wire        clk,          // Clock / 时钟信号
    input  wire        rst_n,        // Active low reset / 低电平有效复位信号
    input  wire        start,        // Start hash operation / 启动哈希运算
    input  wire [1:0]  mode,         // 00:SHA3-256, 01:SHA3-512, 10:SHA3-224, 11:SHA3-384 / 哈希模式选择
    input  wire        msg_last,     // Last message flag / 最后消息块标志
    output reg         pad_start,    // Padding start / 填充启动信号
    output reg         pad_done,     // Padding done / 填充完成信号
    output reg         sponge_start, // Sponge start / 海绵结构启动信号
    output reg         squeeze_en,   // Enable squeeze output / 挤出输出使能
    output reg         busy,         // Operation in progress / 运算忙标志
    output reg         hash_done     // Hash complete / 哈希运算完成
);

    //---------------------------------------------------------------------------
    // Mode definitions / 工作模式定义
    //---------------------------------------------------------------------------
    localparam [1:0] MODE_SHA3_256 = 2'b00;
    localparam [1:0] MODE_SHA3_512 = 2'b01;
    localparam [1:0] MODE_SHA3_224 = 2'b10;
    localparam [1:0] MODE_SHA3_384 = 2'b11;

    //---------------------------------------------------------------------------
    // State machine / 状态机定义
    //---------------------------------------------------------------------------
    localparam [2:0] IDLE    = 3'b000;
    localparam [2:0] PADDING = 3'b001;
    localparam [2:0] ABSORB  = 3'b010;
    localparam [2:0] SQUEEZE = 3'b011;
    localparam [2:0] DONE    = 3'b100;

    reg [2:0] state;

    //---------------------------------------------------------------------------
    // Control FSM / 控制状态机逻辑
    //---------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 复位：将所有寄存器清零，状态回到空闲态
            state        <= IDLE;
            pad_start    <= 1'b0;
            pad_done     <= 1'b0;
            sponge_start <= 1'b0;
            squeeze_en   <= 1'b0;
            busy         <= 1'b0;
            hash_done    <= 1'b0;
        end else begin
            // 默认清零脉冲信号（单周期有效）
            pad_start    <= 1'b0;
            sponge_start <= 1'b0;
            hash_done    <= 1'b0;

            case (state)
                // 空闲态：等待启动信号
                IDLE: begin
                    if (start) begin
                        state     <= PADDING;
                        pad_start <= 1'b1;  // 发出填充启动信号
                        busy      <= 1'b1;  // 置忙标志
                    end
                end

                // 填充态：等待填充模块完成
                PADDING: begin
                    if (pad_done) begin
                        state        <= ABSORB;
                        sponge_start <= 1'b1;  // 发出海绵结构启动信号
                    end
                end

                // 吸收态：等待海绵结构完成吸收
                ABSORB: begin
                    // Wait for sponge to complete absorption / 等待海绵结构完成吸收处理
                    if (msg_last) begin
                        squeeze_en <= 1'b1;  // 使能挤出输出
                        state      <= SQUEEZE;
                    end
                end

                // 挤出态：等待哈希结果输出
                SQUEEZE: begin
                    // Wait for squeeze output / 等待挤出输出完成
                    if (msg_last) begin
                        state     <= DONE;
                        hash_done <= 1'b1;  // 发出哈希完成信号
                    end
                end

                // 完成态：清除忙标志，返回空闲态
                DONE: begin
                    busy  <= 1'b0;
                    state <= IDLE;
                end

                // 默认回到空闲态
                default: state <= IDLE;
            endcase
        end
    end

endmodule
