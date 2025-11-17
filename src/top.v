module top(
    input        clk,          // 系统时钟
    input        rst_n,        // 复位（低有效）
    // SPI主机接口
    input        spi_cs_n,     // SPI片选（主机控制）
    input        spi_clk,      // SPI时钟（主机控制）
    input        spi_mosi,     // SPI主机输出
    inout        spi_miso,     // SPI主机输入
    // AD9220接口
    inout  [11:0] ad9220_din,  // AD9220 12位数据输入
    inout        ad9220_clk,  // AD9220时钟输出（直接使用PLL的10MHz）
    // 输出信号
    output [1:0] pwm_out,       // 4路PWM输出
    output [7:0] io_out       // DDS波形输出
);

wire main_clk;   // 60MHz
wire main_clkd;  // 10MHz

// 使用RPLL生成60MHz和10MHz时钟
Gowin_rPLL u_pll (
    .clkout(main_clk),   // 60MHz输出
    .clkoutd(main_clkd), // 10MHz输出  
    .clkin(clk)          // 输入时钟
);

// 6分频计数器（0-5计数）
reg [2:0] cnt_60m;
reg clk_10m;
always @(posedge main_clk or negedge rst_n) begin
    if (!rst_n) begin
        cnt_60m <= 3'd0;
        clk_10m <= 1'b0;
    end else begin
        if (cnt_60m == 3'd5) begin  // 0-5计数，共6个周期
            cnt_60m <= 3'd0;
            clk_10m <= ~clk_10m; // 每3个输入时钟周期翻转一次
        end  else begin
            cnt_60m <= cnt_60m + 1'b1;
            if (cnt_60m == 3'd2) begin
                clk_10m <= ~clk_10m;
            end
        end
    end
end



// 从机1模式定义
localparam MODE_SRAM_WRITE    = 3'd0;
localparam MODE_SRAM_READ     = 3'd1;  
localparam MODE_DDS_CONFIG    = 3'd2;
localparam MODE_ADC_READ      = 3'd3;
localparam MODE_TF_CONFIG     = 3'd4;
localparam MODE_PWM_MAP       = 3'd5;


// 模式信号
wire [2:0] mode;

// DDS模块
wire [7:0] dds_addr;
wire dds_read_en;
assign dds_read_en = !(mode == MODE_SRAM_WRITE || mode == MODE_SRAM_READ || mode == MODE_DDS_CONFIG);

dds_free_freq u_dds_free_freq (
    .clk(main_clk),      // 使用10MHz时钟
    .rst_n(rst_n),
    .read_en(dds_read_en),
    .data(sram_rdata),
    .addr(dds_addr),
    .freq_limit(freq_addr),
    .divider(freq_cnt),
    .io_out(io_out)
);

// DDS参数锁存
reg [7:0] freq_addr = 8'd0;
reg [7:0] freq_cnt  = 8'd0;

always @(posedge main_clk or negedge rst_n) begin
    if (!rst_n) begin
        freq_addr <= 8'd0;
        freq_cnt  <= 8'd0;
    end else begin
        if (sram_we_cache && mode == MODE_DDS_CONFIG) begin
            freq_addr <= spi_addr;
            freq_cnt  <= dds_freq_cnt;
        end
    end
end




// === 修正：AD9220采集（直接捕获）===
wire [11:0] ad9220_raw_data;  // AD9220原始12位数据
wire [7:0]  adc_data_8bit;    // 转换后的8位数据
//
// 直接使用PLL的10MHz作为AD9220时钟
assign ad9220_clk = mode == MODE_ADC_READ &&  clk_10m;
// assign ad9220_clk = clk_10m;
// assign ad9220_clk = 0;

// AD9220数据采集 - 直接使用系统时钟捕获
reg [11:0] ad9220_raw_data_reg;
reg ad9220_clk_delay;
// assign ad9220_din = 12'b1;
// 延迟一拍AD9220时钟用于边沿检测
always @(posedge main_clk or negedge rst_n) begin
    if (!rst_n) begin
        ad9220_clk_delay <= 1'b0;
    end else begin
        ad9220_clk_delay <= ad9220_clk;
    end
end

// 在AD9220时钟下降沿时捕获数据
always @(posedge main_clk or negedge rst_n) begin
    if (!rst_n) begin
        ad9220_raw_data_reg <= 12'd0;
    end else if (ad9220_clk_delay && !ad9220_clk) begin  // 检测下降沿
        ad9220_raw_data_reg <= ad9220_din;  // 在下降沿时采集数据
    end
end

assign ad9220_raw_data = ad9220_raw_data_reg;

// 12位转8位缩放模块
data_12to8_round u_data_scale (
    .clk(main_clk),          // 使用60MHz时钟
    .rst_n(rst_n),
    .data_12b(ad9220_raw_data),
    .data_8b(adc_data_8bit)
);

// 传递函数PWM处理模块
tf_pwm_processor u_tf_pwm (
    .clk(main_clk),          // 使用60MHz时钟
    .rst_n(rst_n),
    .adc_data(adc_data_8bit),
    .tf_param_addr(tf_param_addr),
    .tf_param_data(tf_param_data),
    .tf_param_we(tf_param_we),
    .pwm_map_addr(pwm_map_addr),
    .pwm_map_data(pwm_map_data),
    .pwm_map_we(pwm_map_we),
    .pwm_out(pwm_out)
);


// SRAM接口
wire [7:0] sram_addr = dds_read_en ? dds_addr : spi_addr;
wire [7:0] sram_wdata;
wire sram_we = sram_we_cache && spi_clk && (mode == MODE_SRAM_WRITE);
wire [7:0] sram_rdata;

sram_module #(
    .SIZE(256*8),
    .WIDTH(8)
) u_sram_module (
    .clk(main_clk),          // 使用60MHz时钟
    .write_en(sram_we),
    .write_address(sram_addr),
    .write_data(sram_wdata),
    .read_address(sram_addr),
    .read_data(sram_rdata)
);


// SPI从机实例化
wire [7:0] spi_addr;
wire sram_we_cache;
wire [7:0] dds_freq_cnt;
wire [7:0] tf_param_addr;
wire [7:0] tf_param_data;
wire tf_param_we;
wire [7:0] pwm_map_addr;
wire [7:0] pwm_map_data;
wire pwm_map_we;

spi_slave u_spi_slave (
    .mode(mode),
    .adc_data(adc_data_8bit),
    .dds_param(dds_freq_cnt),
    .tf_param_addr(tf_param_addr),
    .tf_param_data(tf_param_data),
    .tf_param_we(tf_param_we),
    .pwm_map_addr(pwm_map_addr),
    .pwm_map_data(pwm_map_data),
    .pwm_map_we(pwm_map_we),
    .sram_we(sram_we_cache),
    .spi_cs_n(spi_cs_n),
    .spi_miso(spi_miso),
    .spi_mosi(spi_mosi),
    .spi_clk(spi_clk),
    .sram_addr(spi_addr),
    .sram_wdata(sram_wdata),
    .sram_rdata(sram_rdata),
    .rst_n(rst_n)
);

endmodule

// === 12位转8位缩放模块（保持不变）===
module data_12to8_round (
    input               clk,
    input               rst_n,
    input       [11:0]  data_12b,
    output reg  [7:0]   data_8b
);

reg [23:0] scaled_temp;

always @(*) begin
    scaled_temp = (data_12b * 12'd255) + 12'd2047;
end

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        data_8b <= 8'd0;
    end else begin
        data_8b <= (scaled_temp / 12'd4095);
    end
end

endmodule
