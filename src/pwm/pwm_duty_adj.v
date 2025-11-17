module pwm_duty_adj #(
    parameter PERIOD = 100,      // PWM周期（时钟周期数），可自定义
    parameter WIDTH = $clog2(PERIOD)  // 计数器位宽（自动计算，确保覆盖周期范围）
)(
    input                  clk,    // 时钟输入
    input                  rst_n,  // 异步复位（低电平有效）
    input      [WIDTH-1:0] duty,   // 占空比设置（0~PERIOD，单位：时钟周期）
    output reg             pwm_out // PWM输出
);

// 内部计数器：从0计数到PERIOD-1循环
reg [WIDTH-1:0] counter;

// 计数器逻辑
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        counter <= {WIDTH{1'b0}};  // 复位时计数器清零
    end else begin
        if (counter == PERIOD - 1) begin
            counter <= {WIDTH{1'b0}};  // 计数到周期终点时复位
        end else begin
            counter <= counter + 1'b1; // 正常计数
        end
    end
end

// PWM输出逻辑：计数器值 < 占空比时输出高电平
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        pwm_out <= 1'b0;  // 复位时输出低电平
    end else begin
        pwm_out <= (counter < duty) ? 1'b1 : 1'b0;
    end
end

endmodule
