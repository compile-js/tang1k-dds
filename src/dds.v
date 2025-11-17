module dds_free_freq (
    input        clk,          // 时钟信号（高频，如360MHz）
    input        rst_n,        // 复位信号（低有效）
    input        read_en,      // 读取使能（高有效）
    input wire [7:0] freq_limit,
    input wire [7:0] divider, 

    input  [7:0] data,         // 外部传入的DDS数据
    output [7:0] addr,         // 地址输出（1~freq_limit，无组合延迟）
    output [7:0] io_out        // 波形输出
);

// // 配置参数（可根据需求修改，减少输入端口避免布线延迟）
// wire [7:0] freq_limit = 8'h3c;  // 寻址上限（1~255）
// wire [7:0] freq_limit = 8'd254;  // 寻址上限（1~255）
// wire [7:0] divider = 8'd1;     // 分频系数（≥1）


// --------------------------
// 1. 分频计数器（优化时序，减少组合逻辑）
// --------------------------
reg [7:0] freq_cnt;  // 分频计数器（8位足够，减少位宽降低延迟）
reg       addr_en;   // 地址递增使能（单周期脉冲）

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        freq_cnt <= 8'd0;
        addr_en  <= 1'b0;
    end else if (read_en) begin
        // 合并判断与赋值，减少组合逻辑路径
        {freq_cnt, addr_en} <= (freq_cnt == (divider - 8'd1)) 
            ? {8'd0, 1'b1}       // 计数满：复位计数器+产生使能脉冲
            : {freq_cnt + 8'd1, 1'b0};  // 未计数满：递增+无脉冲
    end else begin
        // read_en无效时锁存状态，避免无意义翻转
        freq_cnt <= freq_cnt;
        addr_en  <= 1'b0;
    end
end


// --------------------------
// 2. 地址计数器（无组合逻辑输出，直接驱动addr）
// --------------------------
reg [7:0] addr_cnt;  // 直接存储地址值（1~freq_limit），8位足够

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        addr_cnt <= 8'd1;  // 复位直接初始化为1（目标地址起点）
    end else if (read_en && addr_en) begin
        // 地址循环逻辑：到达上限后复位到1，否则递增（纯寄存器操作）
        addr_cnt <= (addr_cnt == freq_limit) ? 8'd1 : addr_cnt + 8'd1;
    end
    // 不满足条件时保持当前值（寄存器天然保持，无需额外逻辑）
end

// 地址直接输出寄存器值，无组合逻辑延迟（关键优化点）
assign addr = addr_cnt;


// --------------------------
// 3. 数据锁存（与地址同步，减少判断延迟）
// --------------------------
reg [7:0] io_out_reg;

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        io_out_reg <= 8'd0;
    end else if (read_en && addr_en) begin
        // 仅在地址递增时锁存数据，与地址严格同步
        io_out_reg <= data;
    end
    // 保持状态时无翻转，降低动态功耗
end

assign io_out = io_out_reg;

endmodule
