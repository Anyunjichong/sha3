//=============================================================================
// Module: keccak_f1600
// Description: Keccak-f[1600] permutation core
//              Supports 24-round iterative operation
// 模块描述: Keccak-f[1600] 置换核心
//           支持24轮迭代运算
//=============================================================================

module keccak_f1600 (
    input  wire        clk,          // Clock                          // 时钟信号
    input  wire        rst_n,        // Active low reset               // 低电平有效的异步复位信号
    input  wire        start,        // Start permutation              // 启动置换操作
    input  wire [1599:0] state_in,   // Initial state                  // 初始状态输入 (1600位)
    output reg  [1599:0] state_out,  // Final state                    // 最终状态输出 (1600位)
    output reg          done          // Permutation complete          // 置换完成标志
);

    //---------------------------------------------------------------------------
    // Internal signals / 内部信号定义
    //---------------------------------------------------------------------------
    reg  [1599:0] state_reg;        // Current state register          // 当前状态寄存器
    reg  [4:0]    round_cnt;        // Round counter                   // 轮计数器 (0~23)
    reg           busy;             // Operation in progress           // 忙标志，表示运算进行中
    wire [1599:0] round_out;        // Round output                    // 单轮运算输出

    //---------------------------------------------------------------------------
    // Round instantiation / 轮函数实例化
    //---------------------------------------------------------------------------
    // 实例化 Keccak 轮函数模块，传入当前状态和轮索引，输出经过一轮变换后的状态
    keccak_round u_keccak_round (
        .state_in  (state_reg),
        .round_idx (round_cnt),
        .state_out (round_out)
    );

    //---------------------------------------------------------------------------
    // Control FSM / 控制状态机
    //---------------------------------------------------------------------------
    // 主控制逻辑：采用异步复位，时钟上升沿触发
    // 状态机流程：空闲 -> 加载初始状态 -> 逐轮迭代(24轮) -> 输出结果
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 异步复位：清零所有寄存器
            state_reg <= 1600'h0;
            round_cnt <= 5'd0;
            busy      <= 1'b0;
            done      <= 1'b0;
            state_out <= 1600'h0;
        end else begin
            done <= 1'b0;

            if (start && !busy) begin
                // Load initial state and start
                // 收到启动信号且当前空闲时，加载初始状态并开始运算
                state_reg <= state_in;
                round_cnt <= 5'd0;
                busy      <= 1'b1;
            end else if (busy) begin
                // Process one round per cycle
                // 每个时钟周期处理一轮运算
                state_reg <= round_out;

                if (round_cnt == 5'd23) begin
                    // Last round completed
                    // 第24轮（最后一轮）完成，输出最终结果并置位完成标志
                    busy      <= 1'b0;
                    done      <= 1'b1;
                    state_out <= round_out;
                end else begin
                    // 非最后一轮，轮计数器递增
                    round_cnt <= round_cnt + 1'b1;
                end
            end
        end
    end

endmodule
