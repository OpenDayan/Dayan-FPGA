# NPU AXVU13P Vivado 工程

基于 AXVU13P 板卡的 SoC 原型验证工程，以 Block Design（`soc`）为核心，将大衍等 chisel 生成的 NPU SoC（DUT）通过 AXI 接入 PCIe 与 DDR4，用于上板验证。

## 环境与器件

- 器件：`xcvu13p-fhgb2104-2-i`
- Vivado 版本：2024.2

## Block Design 结构

工程顶层为 `soc_wrapper`，内部 Block Design（`soc`）由以下模块构成：

| 模块 | 说明 |
| --- | --- |
| `xdma` / `qdma` | 可选的 Xilinx PCIe DMA IP，作为上位机访问 SoC 寄存器和 DDR 的入口；默认使用 XDMA |
| `ddr4` | DDR4 存储控制器（16G，偏移 `0x0000000000`），存放数据 |
| `smartconnect_0` | 面向 DDR4 的 AXI 互连，汇聚 DUT 主口（`S01_AXI`…）与 PCIe DMA 的访问 |
| `smartconnect_1` | 面向 DUT 寄存器接口的 AXI 互连，PCIe DMA 主口经其接入 DUT 的 `s_axi` |
| `clk_wiz_0` | 时钟模块，为 DUT 提供输入时钟（默认 50MHz，可脚本修改） |
| `proc_sys_reset` | 复位控制器，为 DUT 及互连提供复位 |

数据通路如下：

- 上位机经 PCIe DMA（`xdma` 或 `qdma`）→ `smartconnect_1` → DUT 寄存器接口（`s_axi`），用于配置/控制 DUT。
- DUT 主口（`m_axi`）→ `smartconnect_0` → `ddr4`，用于读写数据。
- 上位机也可经 `PCIe DMA → smartconnect_1 → smartconnect_0 → ddr4` 直接访问 DDR。

### DUT slave 口地址映射

`add_dut.tcl` 会将 DUT 的寄存器 slave 口 `s_axi/reg0` 与 DDR4 空间映射到所选 PCIe DMA 的地址空间，主机侧偏移/范围由配置项 `dut_addr_*` 与 `ddr_addr_*` 决定：

| 目标空间 | 主机侧偏移 | 主机侧范围 |
| --- | --- | --- |
| DUT 寄存器 `s_axi/reg0` | `dut_addr_offset`（rvtsoc：`0x4000000000`） | `dut_addr_range`（rvtsoc：2G） |
| DDR4 | `ddr_addr_offset`（`0x0000000000`） | `ddr_addr_range`（rvtsoc：16G） |

同时，DUT 主口（`m_axi`）的地址空间也会被映射到 DDR4，使 DUT 可直接访问 `ddr4` 的存储。

XDMA Block Design 由 `src/bd/soc_bd.tcl` 描述，QDMA Block Design 独立保存在 `src/bd/soc_bd_qdma.tcl`。DUT 的挂接与地址分配由 `tcl/add_dut.tcl` 根据所选 DMA 自动完成。

## 同步 RTL 代码

DUT 的 RTL 由 chisel 生成。以 RvtsocWrapper 为例，顶层为 `RvtsocWrapper`：

```bash
./scripts/update_rtl.sh $SRC_PATH RvtsocWrapper
```

`SRC_PATH` 为 chisel 生成代码的路径，可为本地路径或远程路径，如

- 本地路径 `/workspace/Dayan/generated/RvtsocWrapper-RvtsocConfig/`
- 远程路径 `vef:/workspace/Dayan/generated/RvtsocWrapper-RvtsocConfig/`

脚本会将源目录同步到 `src/rtl/`，并将顶层 `RvtsocWrapper.sv` 重命名为 `RvtsocWrapper.v`（若存在）。`src/rtl/filelist.f` 为参与编译的 RTL 文件清单。

## 配置工程

不同 DUT 对应不同的配置，配置文件位于 `tcl/configs/`，通过 `make config` 选择并拷贝为 `tcl/config.tcl`：

```bash
make config CONFIG=rvtsoc
```

当前提供的配置：

- `rvtsoc`（默认）：DUT 为 `RvtsocWrapper`，单 `m_axi` 主口，地址范围 2G，偏移 `0x4000000000`；DDR 范围 16G，偏移 `0x0000000000`。
- `cluster`：DUT 为 `ClusterWrapper`，两个主口 `m_axi_0` / `m_axi_1`。

配置项位于 `tcl/configs/<name>.tcl`，包括：

- `dut_mod_name`：DUT 模块名
- `dut_axi_m_names`：DUT 的 AXI 主口列表
- `dut_addr_range` / `dut_addr_offset`：DUT 寄存器空间在主机的地址范围与偏移
- `ddr_addr_range` / `ddr_addr_offset`：DDR 空间在主机的地址范围与偏移
- `dut_int_name`：DUT 中断信号名

## 生成工程

`FPGA_DMA` 用于选择 PCIe DMA Block Design，可取 `xdma`（默认）或 `qdma`：

```bash
make gen-prj FPGA_DMA=xdma
make gen-prj FPGA_DMA=qdma
```

DMA 选项不改变工程名和输出目录；切换 `FPGA_DMA` 后应重新执行 `make gen-prj`，以对应的 Block Design 覆盖生成工程。

```bash
make gen-prj
```

该步骤创建所选 DMA 对应的 Vivado 工程，导入 `filelist.f` 中的 RTL、构建 Block Design、按配置挂接 DUT 并分配地址、生成顶层 wrapper、添加约束（`src/xdc/`）。

## 脚本修改 DUT 输入时钟频率

生成工程默认为 50MHz，可使用以下命令修改

```bash
cd tcl
./set_clk.tcl 100.000
```

## 脚本编译生成 bitstream

```bash
cd tcl
./syn.tcl
./impl.tcl
```

也可直接使用 make 目标：

```bash
make syn   # 综合
make impl  # 实现 + 写 bitstream，并生成时序/资源报告
```

综合日志（`syn.tcl`）会实时检测 run 状态，出错时打印 `runme.log` 中的 ERROR 并终止。

## 可选 System ILA

在 npu-cluster 根目录选择是否启用调试：

```bash
make verilog-fpga-rts-4c
make syn-fpga-rts-4c FPGA_ILA=1 FPGA_ILA_DEPTH=4096
make impl-fpga FPGA_ILA=1
```

`FPGA_ILA` 本地默认是 `0`，CI 的 `syn-fpga-rts-4c` 和 `impl-fpga-rts-4c` 默认设为 `1`。单核可使用 `syn-fpga-rts`。综合和实现必须使用相同的 `FPGA_ILA` 值；修改采样深度后需要重新生成工程并综合。

| 内容 | `FPGA_ILA=0` | `FPGA_ILA=1` |
| --- | --- | --- |
| 工程 | `npu-axvu13p/` | `npu-axvu13p-ila/` |
| 综合输出 | `out/syn/` | `out/ila/syn/` |
| 实现输出 | `out/impl/` | `out/ila/impl/` |
| 报告 | `rpt/` | `rpt/ila/` |

调试脚本独立放在 `debug/`。System ILA 的 IP 和自带时序约束只在带 ILA 的工程中生成，普通 `src/xdc/` 不包含调试约束，也不添加额外跨时钟例外。关闭 ILA 时，Block Design 不连接观察输出，由综合裁剪这些无负载路径。

一个混合模式 System ILA 同时采集以下内容，使用 `ClusterWrapper.clock`，与四个 RTS 核及 uncore 同频同相：

| 观察对象 | 信号与含义 |
| --- | --- |
| `SLOT_0_AXI` | 直接连接 DUT 的 `s_axi`，即 frontxbar 外部入口。使用 AXI4 interface monitor，包含 AW/AR 地址、ID、len、burst 等属性，以及 W/R 数据和全部五通道握手，可在 Hardware Manager 中按 AXI 总线查看。 |
| `ila_memoryN_*` | 每个对外内存 AXI 口的 AW/AR 全部非零宽度属性；R/W/B 握手、R/B ID、last 和 response。不采 WDATA、RDATA、WSTRB。AXI4 的 W 通道没有独立 ID，通过 AW/B 的 ID 及突发顺序关联。 |
| `ila_memoryN_*_fire` | 对应通道的 `valid && ready`。 |
| `ila_global_cycles` | 64 位全局周期计数器，wrapper 复位时清零，其后每个时钟周期加一，空闲周期也计数。与所有观察信号在同一个 ILA 中采样，可用于计算时间差和吞吐率。 |
| `ila_global_reset` | wrapper 复位状态。 |

Chisel 从实际接口生成 `generated/<配置>/debug/ila_probes.tcl`，维护原生 probe 顺序、名称和位宽。`debug/add_ila.tcl` 按清单连接同名 RTL 输出，System ILA 自动推导位宽；BD 验证后还会检查连接和位宽，避免带着缺失信号进入综合。实现阶段显式导出 `soc_wrapper.ltx`，与 `soc_wrapper.bit` 一起交给 Hardware Manager。

快速检查不运行综合或实现。在 npu-cluster 根目录执行：

```bash
source /eda-tools/env/vivado-2024-2
vivado -mode batch -source fpga/axvu13p/debug/quick_check.tcl -tclargs \
  generated/ClusterWrapper-FpgaQualRtsClusterConfig/debug/ila_probes.tcl \
  build/fpga-ila-quick-check
```

该检查使用生成的 probe 清单创建一个小型 DUT 接口模型，调用正式接线脚本，并在 Vivado 中验证混合模式、AXI 接口和全部命名 probe。通过时输出 `ILA_QUICK_CHECK_PASS`。它不替代完整工程的时序、资源和上板验证。

## 输出目录

- `rpt/`：`impl.tcl` 生成的时序报告 `timing_summary.rpt` 与资源报告 `utilization.rpt`
- `out/syn`、`out/impl`：`make syn` / `make impl` 同步出来的运行结果（runs 目录）
- `npu-axvu13p/`：Vivado 工程目录（已加入 `.gitignore`）

## 生成 Flash 镜像

AXVU13P 的两颗 QSPI Flash 各为 128 MiB，配置为 SPIx8。 Vivado 的 `write_cfgmem -size` 按两颗 Flash 的总容量设置，本工程默认使用 `FLASH_SIZE_MIB=256`。 [AXVU13P 用户手册](https://docs.alinx.com/wiki/AMD-Dev-Board/Virtex-UltraScale/AXVU13P-User-Manual.html)

在板卡工程目录运行以下命令。普通工程默认使用 `out/impl/soc_wrapper.bit`。已有其他整片 bitstream 时通过 `FLASH_BIT` 指定，例如 DFX shell 的 `base.bit`。

```sh
source /eda-tools/env/vivado-2024-2
make flash
make flash FLASH_BIT=out/dfx/base/base.bit
```

镜像从 Flash 地址 `0x0` 开始，输出到输入 bitstream 旁的 `<名称>-flash/`，包括 `<名称>_primary.mcs`、`<名称>_secondary.mcs` 及各自的 `.prm`。在 Hardware Manager 中为 SPIx8 配置存储选择这一对镜像。可用 `FLASH_OUT_DIR` 指定新的输出目录。单独检出板卡即可运行板内的镜像生成脚本。 [write_flash.tcl](tcl/write_flash.tcl)

## 部分重配置

本板卡默认使用 `DFX_TRANSPORT=mcap`。也可在构建 shell 时指定 `DFX_TRANSPORT=jtag`。 [JTAG 操作步骤](../dfx/readme.md#通过-jtag-切换-dut)

本工程使用 Vivado 2024.2。XDMA 和 MCAP、DDR4、SmartConnect、时钟及隔离控制留在静态 shell，`ClusterWrapper` 或 `RvtsocWrapper` 位于可重配置分区。首次实现后导出锁定布线的 shell，后续按 Garnet FireSim 的做法在同一个 shell 上实现替换模块。 [Garnet FireSim](https://github.com/firesim/garnet-firesim)

### 构建静态 shell

按本板卡说明将 DUT 的 `filelist.f` 和 RTL 导入 `src/rtl/`。DFX 使用 Python 3 生成隔离边界，XDMA 启用 `DFX_over_PCIe`。构建时使用 `FPGA_DMA=xdma FPGA_ILA=0`。

为该板卡和 DUT 选定 RP 的 Pblock。可打开同配置的普通工程，在 Vivado Device 视图查看 PCIe、DDR4、时钟和其他静态资源的分布，用 `get_clock_regions` 查看可用的时钟区域。Pblock 要给 DUT 留出 LUT、BRAM、URAM、DSP 和布线空间，并为静态逻辑留出足够的资源。启用 MAT 4× 时，Pblock 还要容纳 SLR0 内的 PartialURAM 布局约束。用本次实现的 DFX DRC、`utilization_rp.rpt` 和时序报告检验所选范围。 [AMD UG909](https://docs.amd.com/r/en-US/ug909-vivado-partial-reconfiguration)

在板卡工程根目录执行下列命令。先将 `AXVU13P_RP_RANGES` 设为本板卡的实际资源范围。多个范围以空格分隔，每个范围采用 `CLOCKREGION_XnYm:CLOCKREGION_XpYq` 或 Vivado 支持的站点范围格式。

```sh
make dfx-base CONFIG=cluster-1c FPGA_DMA=xdma \
  DFX_PBLOCK="$AXVU13P_RP_RANGES"
```

配置由 `CONFIG` 直接读取，可选 `cluster-1c`、`cluster` 和 `rvtsoc`。构建工程位于 `npu-axvu13p-dfx/`，默认输出位于 `out/dfx/base/`。用 `DFX_BASE_DIR` 保留不同 shell 的构建产物。升级到 MCAP 时构建并部署新的 `base.bit`，然后用该 shell 重新构建替换模块。

| 产物 | 用途 |
| --- | --- |
| `base.bit` | 首次整片配置，含初始 DUT |
| `base_rm.bit` | 在同一个 shell 上恢复初始 DUT |
| `static_routed.dcp` | 含空 RP 的锁定静态 shell |
| `base_routed.dcp` | 完整的初始配置，用于 `pr_verify` |

### 构建和加载替换模块

工具位于主仓库的 `fpga/dfx`。从主仓库执行 `git submodule update --init --recursive` 初始化。单独检出本板卡时，可传入 `DFX_FLOW_DIR=/path/to/npu-fpga-dfx` 指定工具位置。

使用 `make dfx-rm` 构建替换模块，再通过 PCIe MCAP 加载该板卡静态 shell 对应的部分 bitstream。 [DFX 工具与操作步骤](../dfx/readme.md)

上板验收时连续切换两个兼容模块，检查 PCIe 链路和枚举、DDR4 中的预置数据及新模块的 AXI 读写和中断。
