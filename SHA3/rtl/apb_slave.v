//=============================================================================
// Module: apb_slave
// Description: APB configuration slave interface
//              Provides register access for SHA3 configuration
// 模块: apb_slave
// 描述: APB 配置从机接口
//       为 SHA3 模块提供寄存器访问接口，用于配置模式、启动操作和中断控制
//=============================================================================

module apb_slave (
    input  wire        pclk,         // APB clock            // APB 时钟信号
    input  wire        presetn,      // APB reset            // APB 复位信号（低有效）

    // APB slave interface
    // APB 从机接口信号
    input  wire [11:0] paddr,        // Address              // APB 地址总线，12位地址空间
    input  wire        psel,         // Select               // APB 片选信号
    input  wire        penable,      // Enable               // APB 使能信号（访问第二阶段）
    input  wire        pwrite,       // Write strobe         // APB 写使能信号，高电平为写操作
    input  wire [31:0] pwdata,       // Write data           // APB 写数据总线
    output reg  [31:0] prdata,       // Read data            // APB 读数据总线
    output reg         pready,       // Ready                // APB 就绪信号，指示传输完成

    // Configuration outputs
    // 配置输出信号
    output reg  [1:0]  cfg_mode,     // SHA3 mode            // SHA3 工作模式选择（如 SHA3-224/256/384/512）
    output reg         cfg_start,    // Start operation      // 启动操作信号（脉冲触发）
    input  wire        status_busy,  // Busy status          // 忙状态输入，表示 SHA3 核心正在运算
    input  wire        status_done,  // Done status          // 完成状态输入，表示 SHA3 运算结束
    output reg         cfg_irq_en    // IRQ enable           // 中断使能信号
);

    //---------------------------------------------------------------------------
    // Register addresses
    // 寄存器地址定义
    //---------------------------------------------------------------------------
    localparam ADDR_CTRL   = 12'h000;  // Control register       // 控制寄存器地址（偏移 0x000）
    localparam ADDR_STATUS = 12'h004;  // Status register        // 状态寄存器地址（偏移 0x004），只读
    localparam ADDR_CFG    = 12'h008;  // Configuration register // 配置寄存器地址（偏移 0x008）
    localparam ADDR_IRQ    = 12'h00C;  // IRQ control register   // 中断控制寄存器地址（偏移 0x00C）

    //---------------------------------------------------------------------------
    // Internal registers
    // 内部寄存器定义
    //---------------------------------------------------------------------------
    reg [31:0] ctrl_reg;   // 控制寄存器：bit[0] 用于触发启动操作
    reg [31:0] cfg_reg;    // 配置寄存器：bit[1:0] 用于选择 SHA3 工作模式
    reg [31:0] irq_reg;    // 中断寄存器：bit[0] 用于中断使能控制

    //---------------------------------------------------------------------------
    // Write logic
    // 写逻辑：在 APB 写传输时将数据写入对应寄存器
    // cfg_start 为单周期脉冲信号，每次写入控制寄存器后自动清零
    //---------------------------------------------------------------------------
    always @(posedge pclk or negedge presetn) begin
        if (!presetn) begin             // 异步复位，低有效
            ctrl_reg  <= 32'h0;
            cfg_reg   <= 32'h0;
            irq_reg   <= 32'h0;
            cfg_start <= 1'b0;
        end else begin
            cfg_start <= 1'b0;          // 默认将 cfg_start 清零（单脉冲行为）

            if (psel && penable && pwrite) begin    // APB 写传输有效条件：片选、使能、写使能同时有效
                case (paddr)
                    ADDR_CTRL: begin                // 写控制寄存器
                        ctrl_reg <= pwdata;
                        if (pwdata[0]) begin        // 写入 bit[0] 为 1 时触发启动操作
                            cfg_start <= 1'b1;
                        end
                    end
                    ADDR_CFG:  cfg_reg <= pwdata;   // 写配置寄存器
                    ADDR_IRQ:  irq_reg <= pwdata;   // 写中断控制寄存器
                    default: ;                      // 无效地址，写操作忽略
                endcase
            end
        end
    end

    //---------------------------------------------------------------------------
    // Read logic
    // 读逻辑：根据地址返回对应寄存器的值
    // 状态寄存器为只读，组合逻辑直接输出 SHA3 核心状态
    // pready 始终为高，表示无需等待周期
    //---------------------------------------------------------------------------
    always @(*) begin
        pready = 1'b1;                  // 无等待状态，传输立即完成

        case (paddr)
            ADDR_CTRL:   prdata = ctrl_reg;                             // 读控制寄存器
            ADDR_STATUS: prdata = {30'h0, status_done, status_busy};    // 读状态寄存器：bit[1]=完成标志, bit[0]=忙标志
            ADDR_CFG:    prdata = cfg_reg;                              // 读配置寄存器
            ADDR_IRQ:    prdata = irq_reg;                              // 读中断控制寄存器
            default:     prdata = 32'h0;                                // 无效地址返回 0
        endcase
    end

    //---------------------------------------------------------------------------
    // Configuration outputs
    // 配置输出：将寄存器中的配置字段映射到输出端口
    // 组合逻辑，寄存器值变化后立即生效
    //---------------------------------------------------------------------------
    always @(*) begin
        cfg_mode   = cfg_reg[1:0];  // 从配置寄存器提取 SHA3 工作模式
        cfg_irq_en = irq_reg[0];   // 从中断寄存器提取中断使能位
    end

endmodule
