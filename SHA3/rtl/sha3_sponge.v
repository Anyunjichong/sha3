//=============================================================================
// Module: sha3_sponge
// Description: SHA3 sponge construction
//              Implements absorb and squeeze phases
//              Configurable rate (r) for different SHA3 variants
// 模块: sha3_sponge
// 描述: SHA3 海绵结构
//       实现吸收（absorb）和挤出（squeeze）两个阶段
//       可配置速率参数（r），支持不同的 SHA3 变体
//=============================================================================

module sha3_sponge #(
    parameter RATE_BITS = 1088  // Rate in bits (default: SHA3-256) // 速率，单位为比特（默认: SHA3-256）
)(
    input  wire        clk,          // Clock                                    // 时钟信号
    input  wire        rst_n,        // Active low reset                         // 低电平有效的异步复位信号
    input  wire        start,        // Start sponge operation                   // 启动海绵运算
    input  wire [63:0] block_in,     // Input block (64-bit)                     // 输入数据块（64位）
    input  wire        block_valid,  // Block input valid                        // 输入数据块有效标志
    input  wire        block_last,   // Last block flag                          // 最后一个数据块标志
    input  wire        squeeze_en,   // Enable squeeze output                    // 使能挤出输出
    output reg  [63:0] data_out,     // Output data                              // 输出数据
    output reg         data_valid,   // Output data valid                        // 输出数据有效标志
    output reg         done          // Operation complete                       // 运算完成标志
);

    //---------------------------------------------------------------------------
    // Parameters
    // 参数定义
    //---------------------------------------------------------------------------
    localparam RATE_WORDS = RATE_BITS / 64;  // Rate in 64-bit words // 速率，以64位字为单位
    localparam STATE_BITS = 1600;            // Keccak 状态宽度（1600比特）

    //---------------------------------------------------------------------------
    // Internal signals
    // 内部信号
    //---------------------------------------------------------------------------
    reg  [1599:0] state;            // Keccak state               // Keccak 状态寄存器
    wire [1599:0] perm_out;         // Permutation output         // 置换函数输出
    reg           perm_start;       // Permutation start          // 置换启动信号
    wire          perm_done;        // Permutation done           // 置换完成信号
    reg  [4:0]    word_cnt;         // Word counter for absorb/squeeze // 吸收/挤出阶段的字计数器
    reg           absorbing;        // Absorb phase flag          // 吸收阶段标志
    reg           squeezing;        // Squeeze phase flag         // 挤出阶段标志

    //---------------------------------------------------------------------------
    // Keccak permutation instantiation
    // Keccak 置换函数实例化
    //---------------------------------------------------------------------------
    keccak_f1600 u_keccak_f1600 (
        .clk      (clk),
        .rst_n    (rst_n),
        .start    (perm_start),
        .state_in (state),
        .state_out(perm_out),
        .done     (perm_done)
    );

    //---------------------------------------------------------------------------
    // Absorb logic
    // 吸收逻辑：将输入数据块异或到状态中
    //---------------------------------------------------------------------------
    wire [1599:0] absorb_state;
    reg  [4:0]    absorb_idx;

    // XOR input block into state at current position
    // 将输入数据块异或到状态的当前位置
    genvar i;
    generate
        for (i = 0; i < 25; i = i + 1) begin : gen_absorb
            if (i < RATE_WORDS) begin : gen_rate
                // 速率区域：将输入块异或到对应位置
                assign absorb_state[i*64 +: 64] = (i == absorb_idx) ?
                    (state[i*64 +: 64] ^ block_in) : state[i*64 +: 64];
            end else begin : gen_cap
                // 容量区域：保持不变
                assign absorb_state[i*64 +: 64] = state[i*64 +: 64];
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Squeeze logic
    // 挤出逻辑：从状态中读取输出数据
    //---------------------------------------------------------------------------
    wire [63:0] squeeze_word;
    assign squeeze_word = state[word_cnt*64 +: 64];  // 按字计数器从状态中提取64位输出

    //---------------------------------------------------------------------------
    // Control FSM
    // 控制有限状态机（FSM）
    //---------------------------------------------------------------------------
    localparam [2:0] IDLE      = 3'b000;  // 空闲状态
    localparam [2:0] ABSORB    = 3'b001;  // 吸收状态
    localparam [2:0] PERMUTE   = 3'b010;  // 置换状态
    localparam [2:0] SQUEEZE   = 3'b011;  // 挤出状态
    localparam [2:0] LAST_PERM = 3'b100;  // 最后一次置换状态

    reg [2:0] fsm_state;  // 当前状态机状态

    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 异步复位：所有寄存器清零
            state      <= {STATE_BITS{1'b0}};
            fsm_state  <= IDLE;
            data_out   <= 64'h0;
            data_valid <= 1'b0;
            done       <= 1'b0;
            perm_start <= 1'b0;
            word_cnt   <= 5'd0;
            absorb_idx <= 5'd0;
            absorbing  <= 1'b0;
            squeezing  <= 1'b0;
        end else begin
            // 默认清除脉冲信号
            perm_start <= 1'b0;
            data_valid <= 1'b0;
            done       <= 1'b0;

            case (fsm_state)
                IDLE: begin
                    // 空闲状态：等待启动信号
                    if (start) begin
                        absorbing  <= 1'b1;     // 进入吸收阶段
                        squeezing  <= 1'b0;
                        absorb_idx <= 5'd0;     // 吸收索引清零
                        word_cnt   <= 5'd0;     // 字计数器清零
                        fsm_state  <= ABSORB;   // 跳转到吸收状态
                    end
                end

                ABSORB: begin
                    // 吸收状态：接收并吸收输入数据块
                    if (block_valid) begin
                        // XOR block into state
                        // 将数据块异或到状态中
                        state <= absorb_state;

                        if (absorb_idx == RATE_WORDS - 1) begin
                            // Rate portion full, permute
                            // 速率区域已满，执行置换操作
                            absorb_idx <= 5'd0;
                            perm_start <= 1'b1;
                            fsm_state  <= PERMUTE;
                        end else begin
                            absorb_idx <= absorb_idx + 1'b1;  // 索引递增
                        end

                        if (block_last) begin
                            // Last block absorbed, prepare for squeeze
                            // 最后一个数据块已吸收，准备进入挤出阶段
                            absorbing <= 1'b0;
                        end
                    end else if (!absorbing && !perm_start) begin
                        // All blocks absorbed, start squeeze if enabled
                        // 所有数据块已吸收，若使能则开始挤出
                        if (squeeze_en) begin
                            squeezing <= 1'b1;
                            word_cnt  <= 5'd0;
                            fsm_state <= SQUEEZE;
                        end else begin
                            done      <= 1'b1;   // 无需挤出，运算完成
                            fsm_state <= IDLE;
                        end
                    end
                end

                PERMUTE: begin
                    // 置换状态：等待 Keccak-f[1600] 置换完成
                    if (perm_done) begin
                        state <= perm_out;       // 更新状态为置换结果

                        if (!absorbing) begin
                            // Absorption complete, go to squeeze
                            // 吸收阶段完成，进入挤出阶段
                            if (squeeze_en) begin
                                squeezing <= 1'b1;
                                word_cnt  <= 5'd0;
                                fsm_state <= SQUEEZE;
                            end else begin
                                done      <= 1'b1;   // 无需挤出，运算完成
                                fsm_state <= IDLE;
                            end
                        end else begin
                            // Continue absorbing
                            // 继续吸收剩余数据块
                            fsm_state <= ABSORB;
                        end
                    end
                end

                SQUEEZE: begin
                    // 挤出状态：逐字输出状态中的数据
                    data_out   <= squeeze_word;  // 输出当前字
                    data_valid <= 1'b1;          // 置位数据有效信号

                    if (word_cnt == RATE_WORDS - 1) begin
                        // Need another permutation for more output
                        // 速率区域已读完，需要再次置换以获取更多输出
                        word_cnt   <= 5'd0;
                        perm_start <= 1'b1;
                        fsm_state  <= LAST_PERM;
                    end else begin
                        word_cnt <= word_cnt + 1'b1;  // 字计数器递增
                    end
                end

                LAST_PERM: begin
                    // 最后一次置换状态：等待置换完成后继续挤出
                    if (perm_done) begin
                        state     <= perm_out;       // 更新状态
                        fsm_state <= SQUEEZE;        // 返回挤出状态继续输出
                    end
                end

                default: fsm_state <= IDLE;  // 默认回到空闲状态
            endcase
        end
    end

endmodule
