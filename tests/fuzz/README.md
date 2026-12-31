# DGS3 / DGS4 随机对比

从 DGS4 worktree 运行。外部模拟器目录的 `fuzz.sh` 是独立入口，不需要替换 `sim` 或 `mta.lua`。如目录没有入口，可用 `install -m 755 tests/fuzz/fuzz.sh ../sim/fuzz.sh` 安装：

```sh
../sim/fuzz.sh --first 1 --count 200 --jobs 4
../sim/fuzz.sh --first 201 --count 1000 --jobs 5 --batch-render
../sim/fuzz.sh --first 1 --count 1 --no-screens --reduce 'event:onDgsKey' --out .sim/wheel
# 不用入口也可直接运行
python3 tests/fuzz/run.py --sim-dir ../sim --first 1 --count 3
```

所有 Lua 回放和 D3D9 截图均走离线 Docker。普通模式使用现有 `render.py` 和 `cmp.py`；批量模式使用相同的绘制清单、D3D9 播放器和比较脚本，只是复用 Wine/Xvfb。每个种子独立输出 TSV、两张最后一帧截图和 `cmp.py` 的并排图；`summary.json` 给出实际完成数和差异分组。截图中不同不等于 bug；DGS3/DGS4 控件样式、裁剪和内部布局也可能有意不同。

- 每种子有 5–30 个公开控件、50–200 个随机操作，另外有填充列表、预热等确定步骤。PRNG 独立于两个资源的 Lua 全局随机状态。覆盖 15 种常用有尺寸的控件、根元素及其后代、相对/绝对定位，以及属性、层级、输入、销毁和换父级。
- 两个世界每步执行相同的计划，比较返回值、是否报错、有相应签名的查询结果，以及共同公开事件的名称、来源、参数与顺序。查询清单由 DGS3 导出的适用家族 getter、通用 getter 和全局状态 getter 组成；逐个存活的测试控件探测。有限范围内会探测带参数查询，如首行首列、首个列表项、两种定位单位；不会猜插件、样式、3D、浏览器或网络 API 所需的对象，也不称这些未覆盖的导出已通过。Lua 数值按九位有效数比较；句柄使用稳定的测试编号或内部控件类型，不比内存地址。相同限定问题的多次出现归为同一个差异键；一个键可能有多个根因。
- `known.lua` 记录每项忽略例外的原因。只在适用的分支归一；例如 DGS3 损坏的 getter 可忽略 DGS3 单侧错误，但仍报告 DGS4 单侧报错。DGS4 独有事件不做双版本比较。
- 批量默认自动缩短最多三个有代表性的行为差异。对任意 TSV 键，可用 `--reduce '键'` 重跑；不带键时取第一个差异。缩短必须保留相同的触发操作和左右结果，删除其它操作直到不能再单独删除一步。输出的 Lua 文件可以复制进 `tests/scenes/`。也可用 `python3 tests/fuzz/reduce_screen.py 1 --sim-dir ../sim` 自动缩短截图差异，要求 cmp.py 的不同像素掩码完全相同；截图结果仍单独保留两侧帧做人工判断，不把有像素差异直接当成行为缺陷。若任务失败，输出日志与不完整计数写进报告，不把失败当作通过。

第二轮保留独立的基础种子计划。`--coverage tabs-menu` 在正常步骤后加入独立的
TabPanel/Menu 创建、选中和点击步骤，可以分开跑 60 个种子，不改变基础覆盖的结果。
重放这类种子时 `--reduce` / `reduce_screen.py` 使用同一个 `--coverage`。

现在报告区分最终截图、DGS3 报错前最后一帧、以及已知状态分叉（不拿分叉后的
截图来比）。`summary.json` 的 `screen_prefixes` 和 `screen_skips` 分别记录原因；
未生成的截图不能算相同。渲染器确实漏图时仍报错退出。

共享测试机上的批量任务先取得共享 CPU 锁。新一轮用 50–60 个种子分批，
每个批次最长 5 分钟；不要在拿不到锁时绕开。未结束的批次可用
`--resume` 续跑，配置和回放源码校验通过时跳过已完成的种子。
`--adopt-revision` 仅供恢复明确知道旧版本、且此前未写运行元数据的中断批次。

```sh
tests/fuzz/locked_batch.sh .sim/fuzz-6001-50 \
  --first 6001 --count 50 --batch-render --jobs 3
```

`python3 tests/fuzz/audit_screens.py .sim/fuzz-6001-50` 将异常区域裁成对照图，
并为每个种子生成一行待填的 `review.tsv`。裁图只用于复核，不自动把相似像素
归为同一个根因。填写可观察原因、处理状态和复现路径后再合并各批的报告。
