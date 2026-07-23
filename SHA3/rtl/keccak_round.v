//=============================================================================
// Module: keccak_round
// Description: Keccak-f[1600] single round implementation
//              Implements all 5 steps: Theta, Rho, Pi, Chi, Iota
// 模块: keccak_round
// 描述: Keccak-f[1600] 单轮实现
//       实现全部 5 个步骤: Theta(θ), Rho(ρ), Pi(π), Chi(χ), Iota(ι)
//=============================================================================

module keccak_round (
    input  wire [1599:0] state_in,   // 1600-bit state input // 1600位状态输入
    input  wire [4:0]    round_idx,  // Round index (0-23) // 轮索引 (0-23)
    output wire [1599:0] state_out   // 1600-bit state output // 1600位状态输出
);

    //---------------------------------------------------------------------------
    // Internal signals // 内部信号
    //---------------------------------------------------------------------------
    wire [63:0] A [0:4][0:4];      // Input state array // 输入状态数组
    wire [63:0] A_theta [0:4][0:4]; // After Theta // 经过 Theta 步骤后的状态
    wire [63:0] A_rho [0:4][0:4];   // After Rho // 经过 Rho 步骤后的状态
    wire [63:0] A_pi [0:4][0:4];    // After Pi // 经过 Pi 步骤后的状态
    wire [63:0] A_chi [0:4][0:4];   // After Chi // 经过 Chi 步骤后的状态
    wire [63:0] A_iota [0:4][0:4];  // After Iota (final output) // 经过 Iota 步骤后的状态（最终输出）

    //---------------------------------------------------------------------------
    // Round constants // 轮常量
    // 24轮 Keccak-f 置换所使用的轮常量，每轮使用不同的常数值
    //---------------------------------------------------------------------------
    reg [63:0] rc;
    always @(*) begin
        case (round_idx)
            5'd0:  rc = 64'h0000000000000001;
            5'd1:  rc = 64'h0000000000008082;
            5'd2:  rc = 64'h800000000000808A;
            5'd3:  rc = 64'h8000000080008000;
            5'd4:  rc = 64'h000000000000808B;
            5'd5:  rc = 64'h0000000080000001;
            5'd6:  rc = 64'h8000000080008081;
            5'd7:  rc = 64'h8000000000008009;
            5'd8:  rc = 64'h000000000000008A;
            5'd9:  rc = 64'h0000000000000088;
            5'd10: rc = 64'h0000000080008009;
            5'd11: rc = 64'h000000008000000A;
            5'd12: rc = 64'h000000008000808B;
            5'd13: rc = 64'h800000000000008B;
            5'd14: rc = 64'h8000000000008089;
            5'd15: rc = 64'h8000000000008003;
            5'd16: rc = 64'h8000000000008002;
            5'd17: rc = 64'h8000000000000080;
            5'd18: rc = 64'h000000000000800A;
            5'd19: rc = 64'h800000008000000A;
            5'd20: rc = 64'h8000000080008081;
            5'd21: rc = 64'h8000000000008080;
            5'd22: rc = 64'h0000000080000001;
            5'd23: rc = 64'h8000000080008008;
            default: rc = 64'h0;
        endcase
    end

    //---------------------------------------------------------------------------
    // State unpacking: linear -> 5x5 array // 状态解包: 线性数组 -> 5x5 二维数组
    // 将 1600 位线性状态拆分为 25 个 64 位的 lane，组织为 5x5 矩阵
    //---------------------------------------------------------------------------
    genvar x, y;
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_unpack_x
            for (y = 0; y < 5; y = y + 1) begin : gen_unpack_y
                assign A[x][y] = state_in[(320*x + 64*y) +: 64];
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Step 1: Theta (θ) // 步骤 1: Theta (θ)
    // C[x] = A[x,0] XOR A[x,1] XOR A[x,2] XOR A[x,3] XOR A[x,4]
    //   对每列进行异或，得到列奇偶校验值
    // D[x] = C[x-1] XOR ROT(C[x+1], 1)
    //   将相邻列的校验值进行异或和循环移位
    // A'[x,y] = A[x,y] XOR D[x]
    //   将 D 值与原始状态异或，完成扩散
    //---------------------------------------------------------------------------
    wire [63:0] C [0:4];  // 列奇偶校验值
    wire [63:0] D [0:4];  // 扩散值

    // 计算每列的 XOR 校验值 C[x]
    assign C[0] = A[0][0] ^ A[0][1] ^ A[0][2] ^ A[0][3] ^ A[0][4];
    assign C[1] = A[1][0] ^ A[1][1] ^ A[1][2] ^ A[1][3] ^ A[1][4];
    assign C[2] = A[2][0] ^ A[2][1] ^ A[2][2] ^ A[2][3] ^ A[2][4];
    assign C[3] = A[3][0] ^ A[3][1] ^ A[3][2] ^ A[3][3] ^ A[3][4];
    assign C[4] = A[4][0] ^ A[4][1] ^ A[4][2] ^ A[4][3] ^ A[4][4];

    // D[x] = C[x-1] XOR ROT(C[x+1], 1) // 计算扩散值 D[x]
    // ROT(..., 1) 表示循环右移 1 位
    assign D[0] = C[4] ^ {C[1][0], C[1][63:1]};
    assign D[1] = C[0] ^ {C[2][0], C[2][63:1]};
    assign D[2] = C[1] ^ {C[3][0], C[3][63:1]};
    assign D[3] = C[2] ^ {C[4][0], C[4][63:1]};
    assign D[4] = C[3] ^ {C[0][0], C[0][63:1]};

    // 对每个 lane 应用 D[x] 异或操作 // Apply D[x] XOR to each lane
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_theta_x
            for (y = 0; y < 5; y = y + 1) begin : gen_theta_y
                assign A_theta[x][y] = A[x][y] ^ D[x];
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Step 2: Rho (ρ) - Rotation offsets table // 步骤 2: Rho (ρ) - 循环移位偏移量表
    // 对每个 lane 进行不同位数的循环左移操作
    //---------------------------------------------------------------------------
    reg [5:0] rot_offset [0:4][0:4];

    always @(*) begin
        // Row 0 // 第 0 行
        rot_offset[0][0] = 6'd0;   rot_offset[0][1] = 6'd36;
        rot_offset[0][2] = 6'd3;   rot_offset[0][3] = 6'd41;
        rot_offset[0][4] = 6'd18;
        // Row 1 // 第 1 行
        rot_offset[1][0] = 6'd1;   rot_offset[1][1] = 6'd44;
        rot_offset[1][2] = 6'd10;  rot_offset[1][3] = 6'd45;
        rot_offset[1][4] = 6'd2;
        // Row 2 // 第 2 行
        rot_offset[2][0] = 6'd62;  rot_offset[2][1] = 6'd6;
        rot_offset[2][2] = 6'd43;  rot_offset[2][3] = 6'd15;
        rot_offset[2][4] = 6'd61;
        // Row 3 // 第 3 行
        rot_offset[3][0] = 6'd28;  rot_offset[3][1] = 6'd55;
        rot_offset[3][2] = 6'd25;  rot_offset[3][3] = 6'd21;
        rot_offset[3][4] = 6'd56;
        // Row 4 // 第 4 行
        rot_offset[4][0] = 6'd27;  rot_offset[4][1] = 6'd20;
        rot_offset[4][2] = 6'd39;  rot_offset[4][3] = 6'd8;
        rot_offset[4][4] = 6'd14;
    end

    // 对每个 lane 执行循环左移操作 // Perform circular left shift on each lane
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_rho_x
            for (y = 0; y < 5; y = y + 1) begin : gen_rho_y
                assign A_rho[x][y] = (A_theta[x][y] >> rot_offset[x][y]) |
                                     (A_theta[x][y] << (64 - rot_offset[x][y]));
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Step 3: Pi (π) // 步骤 3: Pi (π)
    // A'[y, 2x+3y mod 5] = A[x,y]
    // 对 lane 的位置进行置换，将每个 lane 移动到新的坐标位置
    //---------------------------------------------------------------------------
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_pi_x
            for (y = 0; y < 5; y = y + 1) begin : gen_pi_y
                assign A_pi[y][(2*x + 3*y) % 5] = A_rho[x][y];
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Step 4: Chi (χ) // 步骤 4: Chi (χ)
    // A'[x,y] = A[x,y] XOR ((A[x+1,y] XOR 1) AND A[x+2,y])
    // 沿行方向进行非线性运算，是 Keccak 中唯一的非线性步骤
    //---------------------------------------------------------------------------
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_chi_x
            for (y = 0; y < 5; y = y + 1) begin : gen_chi_y
                assign A_chi[x][y] = A_pi[x][y] ^
                                    ((~A_pi[(x+1)%5][y]) & A_pi[(x+2)%5][y]);
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // Step 5: Iota (ι) // 步骤 5: Iota (ι)
    // A'[0,0] = A[0,0] XOR RC
    // 仅修改 lane[0,0]，将轮常量异或到该 lane，打破对称性
    //---------------------------------------------------------------------------
    assign A_iota[0][0] = A_chi[0][0] ^ rc;

    // 其余 lane 直接传递，不作修改 // Other lanes pass through unchanged
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_iota_x
            for (y = 0; y < 5; y = y + 1) begin : gen_iota_y
                if (!(x == 0 && y == 0)) begin : gen_iota_pass
                    assign A_iota[x][y] = A_chi[x][y];
                end
            end
        end
    endgenerate

    //---------------------------------------------------------------------------
    // State packing: 5x5 array -> linear // 状态打包: 5x5 二维数组 -> 线性数组
    // 将 5x5 矩阵重新组合为 1600 位线性状态输出
    //---------------------------------------------------------------------------
    generate
        for (x = 0; x < 5; x = x + 1) begin : gen_pack_x
            for (y = 0; y < 5; y = y + 1) begin : gen_pack_y
                assign state_out[(320*x + 64*y) +: 64] = A_iota[x][y];
            end
        end
    endgenerate

endmodule
