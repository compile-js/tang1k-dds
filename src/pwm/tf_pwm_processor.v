module tf_pwm_processor (
    input clk,
    input rst_n,
    // ADC输入
    input [7:0] adc_data,
    // 传递函数参数配置接口
    input [7:0] tf_param_addr,
    input [7:0] tf_param_data, 
    input tf_param_we,
    // PWM映射配置接口
    input [7:0] pwm_map_addr,
    input [7:0] pwm_map_data,
    input pwm_map_we,
    // PWM输出（4路）
    output reg [3:0] pwm_out
);

// === 参数定义 ===
localparam NUM_STAGES = 8;
localparam NUM_PWM = 4;

// === 状态定义 ===
localparam IDLE = 2'd0;
localparam CALCULATING = 2'd1;
localparam CALCULATING_DELAY = 2'd2;  // 新增延迟状态
localparam UPDATE = 2'd3;

// === 寄存器定义 ===
reg [1:0] calc_state;
reg [7:0] adc_sample;
reg [2:0] calc_counter;
reg [7:0] x_delay [0:NUM_STAGES-1];
reg [7:0] y_delay [0:NUM_STAGES-1];

// 传递函数参数存储
reg [7:0] tf_b0 [0:NUM_STAGES-1];
reg [7:0] tf_b1 [0:NUM_STAGES-1];  
reg [7:0] tf_a1 [0:NUM_STAGES-1];

// PWM映射配置存储
reg [2:0] pwm_mapping [0:NUM_PWM-1];

// === 流水线寄存器 ===
reg [7:0] stage_input;
reg [7:0] stage_output;
reg [2:0] current_stage;
reg [15:0] temp_result;  // 16位中间结果

// 传递函数输出结果
reg [7:0] tf_outputs [0:NUM_STAGES-1];

// PWM映射配置写入（保持不变）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        pwm_mapping[0] <= 3'd0;
        pwm_mapping[1] <= 3'd1;
        pwm_mapping[2] <= 3'd2;
        pwm_mapping[3] <= 3'd3;
    end else if (pwm_map_we) begin
        case (pwm_map_addr)
            8'h50: pwm_mapping[0] <= pwm_map_data[2:0];
            8'h51: pwm_mapping[1] <= pwm_map_data[2:0];
            8'h52: pwm_mapping[2] <= pwm_map_data[2:0];
            8'h53: pwm_mapping[3] <= pwm_map_data[2:0];
        endcase
    end
end

// 传递函数参数写入（保持不变）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        for (int i = 0; i < NUM_STAGES; i = i + 1) begin
            tf_b0[i] <= 8'h10;
            tf_b1[i] <= 8'h00;
            tf_a1[i] <= 8'h00;
        end
    end else if (tf_param_we) begin
        if (tf_param_addr >= 8'h10 && tf_param_addr <= 8'h1F) begin
            tf_b0[tf_param_addr[2:0]] <= tf_param_data;
        end else if (tf_param_addr >= 8'h20 && tf_param_addr <= 8'h2F) begin
            tf_b1[tf_param_addr[2:0]] <= tf_param_data;
        end else if (tf_param_addr >= 8'h30 && tf_param_addr <= 8'h3F) begin
            tf_a1[tf_param_addr[2:0]] <= tf_param_data;
        end
    end
end

// === 修复后的计算状态机 ===
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        calc_state <= IDLE;
        adc_sample <= 8'd0;
        calc_counter <= 3'd0;
        stage_input <= 8'd0;
        stage_output <= 8'd0;
        current_stage <= 3'd0;
        temp_result <= 16'd0;
        
        for (int i = 0; i < NUM_STAGES; i = i + 1) begin
            x_delay[i] <= 8'd0;
            y_delay[i] <= 8'd0;
            tf_outputs[i] <= 8'd0;
        end
    end else begin
        case (calc_state)
            IDLE: begin
                adc_sample <= adc_data;
                calc_counter <= 3'd0;
                current_stage <= 3'd0;
                stage_input <= adc_data;
                calc_state <= CALCULATING;
            end
            
            CALCULATING: begin
                if (calc_counter < NUM_STAGES) begin
                    // 计算当前传递函数输出
                    temp_result <= (tf_b0[current_stage] * stage_input + 
                                  tf_b1[current_stage] * x_delay[current_stage] - 
                                  tf_a1[current_stage] * y_delay[current_stage]);
                    stage_output <= (temp_result >> 4);
                    
                    calc_state <= CALCULATING_DELAY;
                end else begin
                    calc_state <= UPDATE;
                end
            end
            
            CALCULATING_DELAY: begin
                // 保存当前级输出
                tf_outputs[current_stage] <= stage_output;
                
                // 更新延迟寄存器
                x_delay[current_stage] <= stage_input;
                y_delay[current_stage] <= stage_output;
                
                // 准备下一级
                if (current_stage < NUM_STAGES-1) begin
                    stage_input <= stage_output;
                    current_stage <= current_stage + 3'd1;
                end
                
                calc_counter <= calc_counter + 3'd1;
                calc_state <= CALCULATING;
            end
            
            UPDATE: begin
                calc_state <= IDLE;
            end
            
            default: calc_state <= IDLE;
        endcase
    end
end

// PWM输出生成（保持不变）
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        pwm_out <= 4'd0;
    end else if (calc_state == UPDATE) begin
        for (int pwm_idx = 0; pwm_idx < NUM_PWM; pwm_idx = pwm_idx + 1) begin
            int tf_idx = pwm_mapping[pwm_idx];
            pwm_out[pwm_idx] <= (tf_outputs[tf_idx] > 8'd128);
        end
    end
end

endmodule
