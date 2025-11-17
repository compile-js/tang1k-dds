# 创建项目：名称设为fpgapro_project，路径为当前文件夹下的fpgapro目录
# 器件型号保持原GW1N-LV9LQ144C6/I5（根据实际芯片型号可调整）
create_project -name fpga_pro -dir ./fpga -pn 	GW1NZ-LV1QN48C6/I5 -device_version NA -force;

# 导入fpgapro文件夹下的设计文件（假设所有文件在fpgapro/src目录下）
# 请根据实际文件名称和路径调整以下文件名
import_files -file ../../src/top.v
import_files -file ../../src/ram/ram.v      
import_files -file ../../src/dds.v          
import_files -file ../../src/pwm/tf_pwm_processor.v          
import_files -file ../../src/pwm/pwm_duty_adj.v          
import_files -file ../../src/spi_s.v        
import_files -file ../../src/gowin_rpll/gowin_rpll.v        
import_files -file ../../src/pinout.cst     
# import_files -file "./fpga_project/src/时序约束.sdc"           # 替换为实际SDC约束文件
# import_files -file "./fpga_project/src/其他辅助文件.rao"       # 如rao/gvio等辅助文件（按需添加）
# import_files -file "./fpga_project/src/其他辅助文件.gvio"
# import_files -file "./fpga_project/src/其他辅助文件.gpa"

set_option -use_sspi_as_gpio 1
set_option -use_mspi_as_gpio 1
set_option -use_ready_as_gpio 1
set_option -use_done_as_gpio 1
set_option -use_reconfign_as_gpio 1
########## 全局配置 ##########
# 设置输出文件前缀（生成的比特流等文件会以此命名）
set_option -output_base_name fpga_output 
# 设置全局时钟频率（单位：MHz，根据实际需求调整）
set_option -global_freq 27.000 

########## 综合配置 ##########
# 指定综合工具为Gowin自带综合器
set_option -synthesis_tool gowinsynthesis 
# 设置顶层模块名称（必须与设计中的顶层模块名一致）
set_option -top_module top                     # 替换为你的顶层模块名（如main、top等）
# 设置Verilog标准（保持sysv2017，或根据代码调整为v2001等）
set_option -verilog_std sysv2017 
# 使能RAM读写检查
set_option -rw_check_on_ram 1 

########## 布局布线配置 ##########
# 生成SDF时序文件（用于时序仿真）
set_option -gen_sdf 1 
# 生成布局后文件
set_option -gen_posp 1 
# 生成布线后Verilog仿真网表
set_option -gen_verilog_sim_netlist 1 
# 禁止输出寄存器放在IOB（根据需求可改为1启用）
set_option -oreg_in_iob 0 

# 执行全流程（综合→布局布线→生成比特流）
run all 
