//=============================================================================
// Module: sha3_pad
// Description: SHA3 padding module
//              Implements multi-rate padding per FIPS 202
//              Supports SHA3 and SHAKE domain separators
// 中文描述: SHA3 填充模块
//           实现 FIPS 202 标准中的多速率填充 (multi-rate padding)
//           支持 SHA3 和 SHAKE 的域分隔符 (domain separator)
//=============================================================================

module sha3_pad (
    input  wire        clk,          // Clock / 时钟信号
    input  wire        rst_n,        // Active low reset / 低电平有效复位信号
    input  wire        start,        // Start padding / 开始填充信号
    input  wire [63:0] msg_in,       // Message input (64-bit) / 消息输入（64位）
    input  wire [2:0]  msg_len,      // Valid bytes in last word (0-7) / 最后一个字中有效字节数（0-7）
    input  wire        msg_last,     // Last message word flag / 最后一个消息字标志
    input  wire [1:0]  mode,         // 00:SHA3, 01:SHAKE / 工作模式选择：00为SHA3，01为SHAKE
    output reg  [63:0] block_out,    // Padded block output / 填充后的数据块输出
    output reg         block_valid,  // Block output valid / 数据块输出有效信号
    output reg         block_last,   // Last block flag / 最后一个数据块标志
    output reg         done          // Padding complete / 填充完成信号
);

    //---------------------------------------------------------------------------
    // Constants / 常量定义
    //---------------------------------------------------------------------------
    localparam MODE_SHA3  = 2'b00;  // SHA3 模式标识
    localparam MODE_SHAKE = 2'b01;  // SHAKE 模式标识

    // Domain separators / 域分隔符字节
    // SHA3 使用 0x06，SHAKE 使用 0x1F（根据 FIPS 202 标准）
    wire [7:0] ds_byte;
    assign ds_byte = (mode == MODE_SHA3) ? 8'h06 : 8'h1F;

    //---------------------------------------------------------------------------
    // State machine / 状态机定义
    //---------------------------------------------------------------------------
    localparam [2:0] IDLE     = 3'b000;  // 空闲状态，等待开始信号
    localparam [2:0] DATA     = 3'b001;  // 数据传输状态，直接透传消息字
    localparam [2:0] DS_PAD   = 3'b010;  // 域分隔符填充状态，插入域分隔符字节
    localparam [2:0] ZEROS    = 3'b011;  // 零填充状态，补零直至块末尾
    localparam [2:0] FINAL    = 3'b100;  // 最终状态（预留）

    reg [2:0] state;                // 当前状态寄存器
    reg [63:0] buffer;              // 缓冲寄存器，暂存最后一个消息字
    reg [5:0]  zero_cnt;            // Zero padding counter / 零填充计数器
    reg        needs_new_block;     // Padding requires new block / 填充是否需要新数据块

    //---------------------------------------------------------------------------
    // Main FSM / 主有限状态机
    //---------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            // 异步复位：清零所有寄存器和输出信号
            state          <= IDLE;
            block_out      <= 64'h0;
            block_valid    <= 1'b0;
            block_last     <= 1'b0;
            done           <= 1'b0;
            buffer         <= 64'h0;
            zero_cnt       <= 6'd0;
            needs_new_block <= 1'b0;
        end else begin
            // 默认清零脉冲信号（单周期有效）
            block_valid <= 1'b0;
            block_last  <= 1'b0;
            done        <= 1'b0;

            case (state)
                //---------------------------------------------------------------
                // IDLE: 空闲状态
                //       等待 start 信号，判断消息长度并决定处理方式
                //---------------------------------------------------------------
                IDLE: begin
                    if (start) begin
                        if (msg_last) begin
                            // Short message, handle in one block
                            // 短消息（只有一个字），直接进入域分隔符填充阶段
                            buffer <= msg_in;
                            state  <= DS_PAD;
                        end else begin
                            // Pass through data words
                            // 多字消息，直接透传当前数据字
                            block_out   <= msg_in;
                            block_valid <= 1'b1;
                            state       <= DATA;
                        end
                    end
                end

                //---------------------------------------------------------------
                // DATA: 数据传输状态
                //       透传中间消息字，直到收到最后一个字
                //---------------------------------------------------------------
                DATA: begin
                    if (msg_last) begin
                        // 最后一个消息字，缓存后进入填充阶段
                        buffer <= msg_in;
                        state  <= DS_PAD;
                    end else begin
                        // 中间消息字，直接透传输出
                        block_out   <= msg_in;
                        block_valid <= 1'b1;
                    end
                end

                //---------------------------------------------------------------
                // DS_PAD: 域分隔符填充状态
                //         将域分隔符字节插入到最后一个消息字的末尾
                //         根据 msg_len 决定插入位置
                //---------------------------------------------------------------
                DS_PAD: begin
                    // Insert domain separator byte
                    // Position depends on valid bytes in last word
                    // 插入域分隔符字节，位置取决于最后一个字中的有效字节数
                    case (msg_len)
                        3'd0: block_out <= {56'h0, ds_byte};                  // 无有效数据，仅放域分隔符
                        3'd1: block_out <= {48'h0, ds_byte, buffer[7:0]};     // 1字节有效数据 + 域分隔符
                        3'd2: block_out <= {40'h0, ds_byte, buffer[15:0]};    // 2字节有效数据 + 域分隔符
                        3'd3: block_out <= {32'h0, ds_byte, buffer[23:0]};    // 3字节有效数据 + 域分隔符
                        3'd4: block_out <= {24'h0, ds_byte, buffer[31:0]};    // 4字节有效数据 + 域分隔符
                        3'd5: block_out <= {16'h0, ds_byte, buffer[39:0]};    // 5字节有效数据 + 域分隔符
                        3'd6: block_out <= {8'h0, ds_byte, buffer[47:0]};     // 6字节有效数据 + 域分隔符
                        3'd7: block_out <= {ds_byte, buffer[55:0]};           // 7字节有效数据 + 域分隔符
                    endcase

                    block_valid <= 1'b1;

                    // Check if we need more padding
                    // 检查是否还需要更多填充
                    if (msg_len >= 3'd6) begin
                        // Need new block for final padding
                        // 有效字节数 >= 6，域分隔符已占满当前块，需要新块完成填充
                        needs_new_block <= 1'b1;
                        zero_cnt        <= 6'd63;
                        state           <= ZEROS;
                    end else begin
                        // Can fit in current block
                        // 有效字节数 < 6，当前块仍有空间完成所有填充
                        needs_new_block <= 1'b0;
                        zero_cnt        <= 6'd62 - {msg_len, 3'b000};  // 计算剩余需要填充的零字数
                        state           <= ZEROS;
                    end
                end

                //---------------------------------------------------------------
                // ZEROS: 零填充状态
                //        输出全零字，直到计数器归零
                //        最后一个字设置最高位为1（multi-rate padding要求）
                //---------------------------------------------------------------
                ZEROS: begin
                    if (zero_cnt > 6'd0) begin
                        // Output zero word
                        // 输出全零填充字
                        block_out   <= 64'h0;
                        block_valid <= 1'b1;
                        zero_cnt    <= zero_cnt - 1'b1;
                    end else begin
                        // Final word with high bit set
                        // 最终填充字：最高位置1（FIPS 202 multi-rate padding 规范）
                        block_out   <= 64'h8000000000000000;
                        block_valid <= 1'b1;
                        block_last  <= 1'b1;   // 标记为最后一个块
                        done        <= 1'b1;   // 填充完成
                        state       <= IDLE;   // 返回空闲状态
                    end
                end

                // 默认状态：回到空闲
                default: state <= IDLE;
            endcase
        end
    end

endmodule
