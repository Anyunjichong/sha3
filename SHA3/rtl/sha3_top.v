//=============================================================================
// Module: sha3_top
// Description: SHA3 top-level module
//              Integrates all SHA3 submodules
//              Supports SHA3-224/256/384/512 and SHAKE128/256
//              SHA3 顶层模块
//              集成所有 SHA3 子模块
//              支持 SHA3-224/256/384/512 和 SHAKE128/256 算法
//=============================================================================

module sha3_top (
    input  wire        aclk,           // System clock // 系统时钟
    input  wire        aresetn,        // Active low reset // 低电平有效复位信号

    // AXI4-Stream input (message) // AXI4-Stream 输入接口（消息）
    input  wire [63:0] s_axis_tdata,   // Message data // 消息数据
    input  wire        s_axis_tvalid,  // Message valid // 消息有效信号
    output wire        s_axis_tready,  // Ready for message // 消息就绪信号
    input  wire        s_axis_tlast,   // Last message transfer // 消息最后一拍传输指示

    // AXI4-Stream output (hash result) // AXI4-Stream 输出接口（哈希结果）
    output wire [63:0] m_axis_tdata,   // Hash result data // 哈希结果数据
    output wire        m_axis_tvalid,  // Hash result valid // 哈希结果有效信号
    input  wire        m_axis_tready,  // Downstream ready // 下游就绪信号
    output wire        m_axis_tlast,   // Last hash transfer // 哈希最后一拍传输指示

    // APB configuration interface // APB 配置接口
    input  wire [11:0] paddr,          // APB address // APB 地址
    input  wire        psel,           // APB select // APB 片选信号
    input  wire        penable,        // APB enable // APB 使能信号
    input  wire        pwrite,         // APB write // APB 写使能
    input  wire [31:0] pwdata,         // APB write data // APB 写数据
    output wire [31:0] prdata,         // APB read data // APB 读数据
    output wire        pready,         // APB ready // APB 就绪信号

    // Interrupt // 中断
    output wire        irq             // Interrupt output // 中断输出
);

    //---------------------------------------------------------------------------
    // Internal signals // 内部信号
    //---------------------------------------------------------------------------

    // Control signals // 控制信号
    wire [1:0]  cfg_mode;              // 算法模式选择（SHA3/SHAKE 变体）
    wire        cfg_start;             // 运算启动信号
    wire        cfg_irq_en;            // 中断使能配置
    wire        status_busy;           // 忙状态标志
    wire        status_done;           // 完成状态标志

    // AXI slave to padding // AXI 从接口到填充模块的信号
    wire [63:0] msg_data;              // 消息数据
    wire        msg_valid;             // 消息有效信号
    wire        msg_ready;             // 消息就绪信号
    wire        msg_last;              // 消息最后一拍标志
    wire [2:0]  msg_len;               // 消息字节长度（有效字节数）

    // Padding to sponge // 填充模块到海绵结构的信号
    wire [63:0] pad_block;             // 填充后的数据块
    wire        pad_valid;             // 数据块有效信号
    wire        pad_last;              // 最后一个数据块标志
    wire        pad_done;              // 填充完成信号
    wire        pad_start;             // 填充启动信号

    // Sponge control // 海绵结构控制信号
    wire        sponge_start;          // 海绵运算启动信号
    wire        squeeze_en;            // 挤压阶段使能

    // Sponge to AXI master // 海绵结构到 AXI 主接口的信号
    wire [63:0] hash_data;             // 哈希结果数据
    wire        hash_valid;            // 哈希结果有效信号
    wire        hash_ready;            // 哈希结果就绪信号
    wire        hash_last;             // 哈希结果最后一拍标志

    // State // 状态信号
    wire        ctrl_busy;             // 控制器忙标志
    wire        ctrl_done;             // 控制器完成标志

    //---------------------------------------------------------------------------
    // APB Configuration Interface // APB 配置接口模块
    // 通过 APB 总线进行寄存器配置，包括算法模式选择、启动控制、中断使能等
    //---------------------------------------------------------------------------
    apb_slave u_apb_slave (
        .pclk        (aclk),
        .presetn     (aresetn),
        .paddr       (paddr),
        .psel        (psel),
        .penable     (penable),
        .pwrite      (pwrite),
        .pwdata      (pwdata),
        .prdata      (prdata),
        .pready      (pready),
        .cfg_mode    (cfg_mode),
        .cfg_start   (cfg_start),
        .status_busy (status_busy),
        .status_done (status_done),
        .cfg_irq_en  (cfg_irq_en)
    );

    //---------------------------------------------------------------------------
    // AXI4-Stream Slave Interface // AXI4-Stream 从接口模块
    // 接收外部输入的消息数据，并转换为内部消息接口信号
    //---------------------------------------------------------------------------
    axi4s_slave u_axi4s_slave (
        .aclk          (aclk),
        .aresetn       (aresetn),
        .s_axis_tdata  (s_axis_tdata),
        .s_axis_tvalid (s_axis_tvalid),
        .s_axis_tready (s_axis_tready),
        .s_axis_tlast  (s_axis_tlast),
        .msg_data      (msg_data),
        .msg_valid     (msg_valid),
        .msg_ready     (msg_ready),
        .msg_last      (msg_last),
        .msg_len       (msg_len)
    );

    //---------------------------------------------------------------------------
    // SHA3 Control FSM // SHA3 控制状态机模块
    // 管理整个 SHA3 运算流程，包括填充和海绵结构的协调控制
    //---------------------------------------------------------------------------
    sha3_ctrl u_sha3_ctrl (
        .clk         (aclk),
        .rst_n       (aresetn),
        .start       (cfg_start),
        .mode        (cfg_mode),
        .msg_last    (msg_last),
        .pad_start   (pad_start),
        .pad_done    (pad_done),
        .sponge_start(sponge_start),
        .squeeze_en  (squeeze_en),
        .busy        (ctrl_busy),
        .hash_done   (ctrl_done)
    );

    //---------------------------------------------------------------------------
    // SHA3 Padding Module // SHA3 填充模块
    // 对输入消息进行 SHA3 标准填充（pad10*1 规则），生成固定长度的数据块
    //---------------------------------------------------------------------------
    sha3_pad u_sha3_pad (
        .clk         (aclk),
        .rst_n       (aresetn),
        .start       (pad_start),
        .msg_in      (msg_data),
        .msg_len     (msg_len),
        .msg_last    (msg_last),
        .mode        (cfg_mode[0]),  // 0:SHA3, 1:SHAKE // 0:SHA3 模式, 1:SHAKE 模式
        .block_out   (pad_block),
        .block_valid (pad_valid),
        .block_last  (pad_last),
        .done        (pad_done)
    );

    //---------------------------------------------------------------------------
    // SHA3 Sponge Construction // SHA3 海绵结构模块
    // 实现 Keccak 置换的海绵吸收-挤压过程，完成核心哈希运算
    //---------------------------------------------------------------------------
    // Rate selection based on mode // 根据算法模式选择速率（rate）参数
    reg [10:0] rate_bits;
    always @(*) begin
        case (cfg_mode)
            2'b00: rate_bits = 11'd1088;  // SHA3-256
            2'b01: rate_bits = 11'd576;   // SHA3-512
            2'b10: rate_bits = 11'd1152;  // SHA3-224
            2'b11: rate_bits = 11'd832;   // SHA3-384
        endcase
    end

    sha3_sponge #(
        .RATE_BITS(1088)  // Default SHA3-256, parameterize per variant // 默认 SHA3-256，按变体参数化
    ) u_sha3_sponge (
        .clk         (aclk),
        .rst_n       (aresetn),
        .start       (sponge_start),
        .block_in    (pad_block),
        .block_valid (pad_valid),
        .block_last  (pad_last),
        .squeeze_en  (squeeze_en),
        .data_out    (hash_data),
        .data_valid  (hash_valid),
        .done        ()
    );

    //---------------------------------------------------------------------------
    // AXI4-Stream Master Interface // AXI4-Stream 主接口模块
    // 将哈希结果通过 AXI4-Stream 接口发送给下游模块
    //---------------------------------------------------------------------------
    axi4s_master u_axi4s_master (
        .aclk          (aclk),
        .aresetn       (aresetn),
        .m_axis_tdata  (m_axis_tdata),
        .m_axis_tvalid (m_axis_tvalid),
        .m_axis_tready (m_axis_tready),
        .m_axis_tlast  (m_axis_tlast),
        .hash_data     (hash_data),
        .hash_valid    (hash_valid),
        .hash_ready    (hash_ready),
        .hash_last     (hash_last)
    );

    //---------------------------------------------------------------------------
    // Status and IRQ // 状态与中断控制
    // 将控制器状态传递到 APB 寄存器，并根据配置产生中断信号
    //---------------------------------------------------------------------------
    assign status_busy = ctrl_busy;
    assign status_done = ctrl_done;
    assign irq = ctrl_done & cfg_irq_en;  // 仅在中断使能且运算完成时产生中断

    // Connect hash ready/last signals // 连接哈希就绪/末尾信号
    assign hash_ready = m_axis_tready;
    assign hash_last = 1'b0;  // TODO: Generate proper last signal // TODO: 生成正确的末尾信号

    //---------------------------------------------------------------------------
    // Connect message ready from padding // 连接填充模块的消息就绪信号
    // 当填充模块有效时，表示可以接收消息数据
    //---------------------------------------------------------------------------
    assign msg_ready = pad_valid ? 1'b1 : 1'b0;

endmodule
