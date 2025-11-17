module spi_slave(
  input [7:0] sig_ch,     // 8通道数字信号（1位/通道，[0]ch0~[7]ch7，直接组成8位）
  input spi_cs_n,         // SPI片选（低有效）
  output wire spi_miso,   // SPI从机输出
  input spi_mosi,         // SPI从机输入
  input spi_clk,          // SPI时钟
  output wire [7:0] sram_addr,  // SRAM地址输出
  output wire [7:0] sram_wdata, // 写入SRAM的数据
  input wire [7:0] sram_rdata,  // 从SRAM读出的数据
  // 模式解析（0-4）
  output wire [2:0] mode ,
  output reg sram_we,
  input rst_n,            // 复位（低有效）
  input [7:0] adc_data,   // ADC数据（模式3，8位）
  output reg [7:0] dds_param,   // DDS参数寄存器（模式2设置）
  // 传递函数参数接口
  output reg [7:0] tf_param_addr,
  output reg [7:0] tf_param_data,
  output reg tf_param_we,
  // PWM映射配置接口
  output reg [7:0] pwm_map_addr,   // PWM映射配置地址
  output reg [7:0] pwm_map_data,   // PWM映射配置数据
  output reg pwm_map_we            // PWM映射写使能
);


  // 从机1模式定义
  localparam MODE_SRAM_WRITE    = 3'd0;  // SRAM写入模式（DDS波形数据）
  localparam MODE_SRAM_READ     = 3'd1;  // SRAM读取模式  
  localparam MODE_DDS_CONFIG    = 3'd2;  // DDS参数配置模式
  localparam MODE_ADC_READ      = 3'd3;  // ADC读取模式（忽略地址）
  localparam MODE_TF_CONFIG     = 3'd4;  // 传递函数配置模式
  localparam MODE_PWM_MAP       = 3'd5;  // PWM输出映射配置模式

  reg [7:0] cmd_reg;      // 命令寄存器：[2:0]模式位（0-5）
  reg [7:0] addr;         // 地址寄存器（8位，模式0/1/2/3用）
  reg [7:0] data_buf;     // 接收数据缓冲（写操作专用）
  reg [7:0] dout_buf;     // 发送数据缓冲（读操作专用）
  reg [4:0] counter;      // 位计数器（1~16，16位传输：8位地址+8位数据）
  
  assign mode = cmd_reg[2:0];
  // SRAM接口映射
  assign sram_addr = addr;
  assign sram_wdata = data_buf;

  // MISO输出逻辑：写模式高阻，读模式输出最高位
  assign spi_miso = spi_cs_n ? 1'bz : 
                   (mode == MODE_SRAM_WRITE || mode == MODE_DDS_CONFIG || 
                    mode == MODE_TF_CONFIG || mode == MODE_PWM_MAP) ? 
                   1'bz : dout_buf[7];


  // 主接收逻辑（下降沿采样spi_mosi）
  always @(negedge spi_clk or negedge rst_n) begin
    if (!rst_n) begin
      addr <= 8'd0;
      data_buf <= 8'd0;
      cmd_reg <= 8'd0;
      dds_param <= 8'd0;
      tf_param_addr <= 8'd0;
      tf_param_data <= 8'd0;
      tf_param_we <= 1'b0;
      pwm_map_addr <= 8'd0;
      pwm_map_data <= 8'd0;
      pwm_map_we <= 1'b0;
      sram_we <= 1'b0;
    end else if (!spi_cs_n) begin  // 片选有效时
      
      sram_we <= 1'b0;
      tf_param_we <= 1'b0;
      pwm_map_we <= 1'b0;
      
      // 前8位地址（counter=1~8）
      if (counter <= 8) begin
        addr <= {addr[6:0], spi_mosi};  // 移位接收地址（高位先入）
      end
      // 后8位数据（counter=9~16）：写模式处理
      else if (counter <= 16) begin
        data_buf <= {data_buf[6:0], spi_mosi};  // 移位接收数据（高位先入）
        
        // // 第16位完成，执行写操作
        // if (counter == 16) begin
        //   if (addr == 8'd0) begin  // 地址0：更新模式
        //     cmd_reg <= {data_buf[6:0], spi_mosi};  // 保留低3位模式位
        //   end
        //   else if(mode == 3'd0) begin
        //       sram_we <= 1'b1;  // 产生写使能脉冲
        //   end
        //   else if (mode == 3'd2) begin  // 模式2：设置DDS参数
        //     dds_param <= {data_buf[6:0], spi_mosi};
        //       sram_we <= 1'b1;  // 产生写使能脉冲
        //   end
        // end

        if (counter == 16) begin
          if (addr == 8'd0) begin  // 地址0：更新模式
            // cmd_reg <= {5'b00000, data_buf[2:0]};  // 只保留低3位模式位
            cmd_reg <= {data_buf[6:0], spi_mosi};  // 保留低3位模式位
          end
          else begin
            case (mode)
              MODE_SRAM_WRITE: begin
                sram_we <= 1'b1;  // SRAM写使能
              end
              MODE_DDS_CONFIG: begin  
                dds_param <= {data_buf[6:0], spi_mosi}; // 设置DDS参数
                sram_we <= 1'b1;  // SRAM写使能
              end
              MODE_TF_CONFIG: begin
                // 传递函数配置：地址范围0x10-0x4F
                if (addr >= 8'h10 && addr <= 8'h4F) begin
                  tf_param_addr <= addr;
                  tf_param_data <= {data_buf[6:0], spi_mosi};
                  tf_param_we <= 1'b1;  // 传递函数参数写使能
                end
              end
              MODE_PWM_MAP: begin
                // PWM映射配置：地址0x50-0x53对应PWM0-PWM3
                if (addr >= 8'h50 && addr <= 8'h53) begin
                  pwm_map_addr <= addr;
                  pwm_map_data <= {data_buf[6:0], spi_mosi};
                  pwm_map_we <= 1'b1;  // PWM映射写使能
                end
              end
              default: begin
                // 其他模式不处理数据写入
              end
            endcase
          end
        end


      end
    end
  end


  // 发送逻辑（上升沿更新输出）
  always @(posedge spi_clk or negedge rst_n) begin
    if (!rst_n) begin
      dout_buf <= 8'd0;
    end else if (!spi_cs_n) begin  // 片选有效时
      // 读模式（1/3）：地址完成后加载数据并移位
      if (mode == MODE_SRAM_READ || mode == MODE_ADC_READ) begin
        // 地址接收完成（counter=8）：预加载数据
        if (counter == 8) begin
          case (mode)
            MODE_SRAM_READ: dout_buf <= sram_rdata;  // 模式1：读SRAM
            MODE_ADC_READ:  dout_buf <= adc_data;    // 模式3：读ADC（忽略地址）
            default: dout_buf <= 8'd0;
          endcase
        end
        // 数据位发送（counter=9~15）：移位输出（高位先出）
        else  begin
          dout_buf <= {dout_buf[6:0], 1'b0};
        end
      end
    end else begin
      // 片选无效时预加载数据，为下一次传输做准备
      case (mode)
        MODE_SRAM_READ: dout_buf <= sram_rdata;
        MODE_ADC_READ:  dout_buf <= adc_data;
        default: dout_buf <= 8'd0;
      endcase
    end
  end


  // 计数器控制（精简逻辑：1~16计数）
  always @(posedge spi_clk or posedge spi_cs_n) begin
    if (spi_cs_n) begin  // 片选无效时清零
      counter <= 5'd0;
    end else begin
      counter <= (counter <= 16) ? counter + 1'b1 : counter;  // 计数到16后保持
    end
  end

endmodule
