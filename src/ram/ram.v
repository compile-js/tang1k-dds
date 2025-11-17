`timescale 1ns / 1ps

// 独立SRAM模块：包含存储阵列、读写控制逻辑，参数化设计支持灵活配置
module sram_module #(
    parameter RAM_FILE = "none",
    parameter SIZE  = 512*8,    // 总存储容量（bit），默认512字节（4096bit）
    parameter WIDTH = 8         // 数据位宽（bit），默认8bit（1字节）
) (
    input  wire                          clk,        // 时钟信号（与原设计同步）
    input  wire                          write_en,   // 写使能（1=允许写入）
    input  wire [$clog2(SIZE/(WIDTH/8))-1:0] write_address, // 写地址（按字节寻址）
    input  wire [WIDTH-1:0]              write_data, // 待写入数据
    input  wire [$clog2(SIZE/(WIDTH/8))-1:0] read_address,  // 读地址（按字节寻址）
    output reg  [WIDTH-1:0]              read_data   // 读出数据（同步输出）
);

// 存储阵列：声明为Block RAM（保留原属性，确保综合方向）
(* ram_style = "block" *)
reg [WIDTH-1:0] memory [(SIZE/(WIDTH/8))-1:0]; // 深度 = 总容量/位宽 = 字节数

// 先定义内存深度（根据SIZE和WIDTH计算）
localparam DEPTH = (SIZE / (WIDTH / 8));  // 对应memory的索引范围：0~DEPTH
integer i;
initial begin
    // 根据RAM_FILE参数选择初始化方式
    if (RAM_FILE == "none") begin
        // // 无文件时，用循环初始化（示例：值为索引i的低WIDTH位）
        // for (i = 0; i < DEPTH; i++) begin  // 遍历所有内存单元
        //     memory[i] = (i);  // 初始化值为索引i（自动截断为WIDTH位）
        //     // 可根据需求修改初始化值，例如：memory[i] = (i * 3) % (1 << WIDTH);
        // end
    end else begin
        // 有文件时，从hex文件读取初始化数据（适配一维数组）
        $readmemh(RAM_FILE, memory);  // 读取十六进制文件到memory
        // 若文件是二进制，可替换为$readmemb(RAM_FILE, memory);
    end
end



// initial $readmemh("ram/code.hex",memory);
// 读操作：同步复位+时钟，确保读数据稳定（与原设计时序一致）
always @(posedge clk) begin
    if (~write_en) begin
        read_data <= memory[read_address]; // 时钟上升沿读取指定地址数据
    end
    else begin
        memory[write_address] <= write_data; // 写使能1时，时钟上升沿写入数据
    end
end


endmodule
