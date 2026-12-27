--[[
================================================================================
DGS4 QR Code 生成器（纯 Lua，无位运算依赖）
================================================================================

移植自 Nayuki QR-Code-generator 的 C 版（MIT License）
https://github.com/nayuki/QR-Code-generator
本地文件参考：QRCode/qrcodegen.c / QRCode/qrcodegen.h

为什么手写而不编译 C：MTA 客户端是 Lua VM，无法直接加载 C 库；且 MTA 的
Lua 5.1 没有 bit / bit32 位运算库（实测 type(bit)==nil、type(bit32)==nil），
所以这里把所有位运算都用【算术 + 查表】替代：

  · GF(256) 乘法     → 预计算 log/exp 表（生成元 0x02，模 0x11D）
  · 异或 XOR         → 预计算 4/8 位异或表（bxorByte 直接查表，bxor 逐字节）
  · 位读取 (x>>i)&1  → floor(x / 2^i) % 2
  · 左移 x<<k / 右移 → x * 2^k / floor(x / 2^k)

模块矩阵用一维表 modules[y*qrsize + x + 1] = true/false（true=dark）。这是
对 C 里 uint8 位图（每个 module 占 1 bit）的直接替换，天然规避了位图位运算。

【性能优化（相对初版逐位实现）】
  · xor4/xor8 查表替换逐位 XOR（bxor 从 O(位数) 降到 O(字节数)）
  · RAW_MODULES / DATA_CODEWORDS / CHAR_COUNT_BITS / ALIGN_POS 缓存容量与对齐
  · Reed-Solomon 内层用预计算 genMul[j][factor] 表，去掉 gf_log/gf_exp 反复查表
  · appendBitsToBuffer 用 POW2 / BIT_MASK 查表，去掉 2^i 与逐位 getBit
  · drawCodewords 预计算 zigzag 数据模块顺序 order，去掉每模块功能判定
  · 掩码用 maskFlips 翻转列表 + flipMask，去掉 8 次全矩阵 applyMask 扫描
  · getPenaltyScore 内联 getMod、复用 runHistory，行/列统一为 scanLineFinderPenalty

支持：byte 模式（UTF-8 字节），4 级纠错（L/M/Q/H），版本 1-40 自动选择，
自动掩码选择（8 种掩码 + 惩罚评分）。
================================================================================
]]

-- ============ 位运算辅助（查表优化）============

local floor = math.floor
local abs = math.abs

-- 2 的幂表：POW2[i+1] = 2^i（i ∈ 0..31）
local POW2 = {}
for i = 0, 31 do POW2[i + 1] = 2^i end

-- 位掩码表：BIT_MASK[bitOff+1] = 2^bitOff（bitOff ∈ 0..7，从字节 MSB 数起）
-- bitOff=0 → 1(LSB) ... bitOff=7 → 128(MSB)。注意是【升序】，与 2^bitOff 对齐。
local BIT_MASK = { 1, 2, 4, 8, 16, 32, 64, 128 }

-- 4 位异或表：xor4[a*16 + b + 1] = a xor b（一次性构造，256 项）
local xor4 = {}
for a = 0, 15 do
	local abase = a * 16
	for b = 0, 15 do
		local r, aa, bb, p = 0, a, b, 1
		for _ = 1, 4 do
			if (aa % 2) ~= (bb % 2) then r = r + p end
			aa = (aa - aa % 2) / 2
			bb = (bb - bb % 2) / 2
			p = p * 2
		end
		xor4[abase + b + 1] = r
	end
end

-- 8 位异或表：xor8[a*256 + b + 1] = a xor b（一次性构造，65536 项）
local xor8 = {}
for a = 0, 255 do
	local aLow, aHigh = a % 16, floor(a / 16)
	local abase = a * 256
	for b = 0, 255 do
		xor8[abase + b + 1] =
			xor4[aLow * 16 + (b % 16) + 1] +
			xor4[aHigh * 16 + floor(b / 16) + 1] * 16
	end
end

-- 8 位异或（单字节）
local function bxorByte(a, b)
	return xor8[a * 256 + b + 1]
end

-- 通用异或（任意非负整数，逐字节查表）
local function bxor(a, b)
	local r, shift = 0, 1
	while a > 0 or b > 0 do
		local an, bn = a % 256, b % 256
		r = r + xor8[an * 256 + bn + 1] * shift
		a = floor(a / 256)
		b = floor(b / 256)
		shift = shift * 256
	end
	return r
end

-- 取 x 的第 i 位（i 从 0 开始，最低位）
local function getBit(x, i)
	return floor(x / POW2[i + 1]) % 2
end

-- ============ GF(256) 查表（生成元 0x02，不可约多项式 0x11D）============

local gf_exp = {}
local gf_log = {}
do
	local x = 1
	for i = 0, 254 do
		gf_exp[i] = x
		gf_log[x] = i
		x = x * 2
		if x >= 256 then
			x = bxor(x, 0x11D)
		end
	end
	for i = 255, 510 do
		gf_exp[i] = gf_exp[i - 255]
	end
end

local function gf_mul(a, b)
	if a == 0 or b == 0 then return 0 end
	return gf_exp[gf_log[a] + gf_log[b]]
end

-- ============ 纠错级别 / 模式常量 ============

local ECC_LOW, ECC_MEDIUM, ECC_QUARTILE, ECC_HIGH = 0, 1, 2, 3
local MODE_BYTE = 0x4

-- 每块纠错码字数（ecl+1 行，version 直接做索引，1-40）
local ECC_CODEWORDS_PER_BLOCK = {
	{ -- LOW
		7,10,15,20,26,18,20,24,30,18,20,24,26,30,22,24,28,30,28,28,28,28,30,30,26,28,30,30,30,30,30,30,30,30,30,30,30,30,30,30,
	},
	{ -- MEDIUM
		10,16,26,18,24,16,18,22,22,26,30,22,22,24,24,28,28,26,26,26,26,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,28,
	},
	{ -- QUARTILE
		13,22,18,26,18,24,18,22,20,24,28,26,24,20,30,24,28,28,26,30,28,30,30,30,30,28,30,30,30,30,30,30,30,30,30,30,30,30,30,30,
	},
	{ -- HIGH
		17,28,22,16,22,28,26,26,24,28,24,28,22,24,24,30,28,28,26,28,30,24,30,30,30,30,30,30,30,30,30,30,30,30,30,30,30,30,30,30,
	},
}

-- 纠错块数（ecl+1 行，version 直接做索引）
local NUM_ERROR_CORRECTION_BLOCKS = {
	{ -- LOW
		1,1,1,1,1,2,2,2,2,4,4,4,4,4,6,6,6,6,7,8,8,9,9,10,12,12,12,13,14,15,16,17,18,19,19,20,21,22,24,25,
	},
	{ -- MEDIUM
		1,1,1,2,2,4,4,4,5,5,5,8,9,9,10,10,11,13,14,16,17,17,18,20,21,23,25,26,28,29,31,33,35,37,38,40,43,45,47,49,
	},
	{ -- QUARTILE
		1,1,2,2,4,4,6,6,8,8,8,10,12,16,12,17,16,18,21,20,23,23,25,27,29,34,34,35,38,40,43,45,48,51,53,56,59,62,65,68,
	},
	{ -- HIGH
		1,1,2,4,4,4,5,6,8,8,11,11,16,16,18,16,19,21,25,25,25,34,30,32,35,37,40,42,45,48,51,54,57,60,63,66,70,74,77,81,
	},
}

-- 格式信息里纠错级别的 2 位编码（LOW/MEDIUM/QUARTILE/HIGH → 1/0/3/2）
local FORMAT_ECC_BITS = { 1, 0, 3, 2 }

-- ============ 模块矩阵读写 ============

-- mod 是一维表，mod[y*qrsize + x + 1] = true(dark) / nil 或 false(light)
local function getMod(mod, qrsize, x, y)
	return mod[y * qrsize + x + 1] == true
end

local function setMod(mod, qrsize, x, y, isDark)
	mod[y * qrsize + x + 1] = isDark
end

local function setModUnbounded(mod, qrsize, x, y, isDark)
	if x >= 0 and x < qrsize and y >= 0 and y < qrsize then
		setMod(mod, qrsize, x, y, isDark)
	end
end

local function fillRectangle(mod, qrsize, left, top, width, height)
	for dy = 0, height - 1 do
		for dx = 0, width - 1 do
			setMod(mod, qrsize, left + dx, top + dy, true)
		end
	end
end

-- ============ 容量计算 ============

-- 去除功能模块后可容纳的数据位总数（含 remainder bits，可能不是 8 的倍数）
local function getNumRawDataModules(ver)
	local result = (16 * ver + 128) * ver + 64
	if ver >= 2 then
		local numAlign = floor(ver / 7) + 2
		result = result - ((25 * numAlign - 10) * numAlign - 55)
		if ver >= 7 then result = result - 36 end
	end
	return result
end

local function getNumDataCodewords(version, ecl)
	return floor(getNumRawDataModules(version) / 8)
		- ECC_CODEWORDS_PER_BLOCK[ecl + 1][version] * NUM_ERROR_CORRECTION_BLOCKS[ecl + 1][version]
end

-- byte 模式字符计数字段的位宽
local function numCharCountBits(mode, version)
	local i = floor((version + 7) / 17) + 1
	local BYTE_BITS = { 8, 16, 16 }
	return BYTE_BITS[i]
end

-- 缓存：RAW_MODULES[v] / DATA_CODEWORDS[ecl+1][v] / CHAR_COUNT_BITS[v]（版本 1-40）
local RAW_MODULES = {}
for v = 1, 40 do RAW_MODULES[v] = getNumRawDataModules(v) end

local DATA_CODEWORDS = {}
for ecl = 0, 3 do
	DATA_CODEWORDS[ecl + 1] = {}
	for v = 1, 40 do
		DATA_CODEWORDS[ecl + 1][v] =
			floor(RAW_MODULES[v] / 8)
			- ECC_CODEWORDS_PER_BLOCK[ecl + 1][v] * NUM_ERROR_CORRECTION_BLOCKS[ecl + 1][v]
	end
end

local CHAR_COUNT_BITS = {}
for v = 1, 40 do
	CHAR_COUNT_BITS[v] = ({ 8, 16, 16 })[floor((v + 7) / 17) + 1]
end

local function getNumRawDataModulesCached(version)
	return RAW_MODULES[version]
end

local function getNumDataCodewordsCached(version, ecl)
	return DATA_CODEWORDS[ecl + 1][version]
end

local function numCharCountBitsCached(mode, version)
	return CHAR_COUNT_BITS[version]
end

-- ============ 对齐图案位置 ============

local function getAlignmentPatternPositions(version)
	if version == 1 then return {} end
	local numAlign = floor(version / 7) + 2
	local step = floor((version * 8 + numAlign * 3 + 5) / (numAlign * 4 - 4)) * 2
	local result = {}
	result[1] = 6
	local pos = version * 4 + 10
	for i = numAlign, 2, -1 do
		result[i] = pos
		pos = pos - step
	end
	return result
end

local ALIGN_POS = {}
for v = 1, 40 do ALIGN_POS[v] = getAlignmentPatternPositions(v) end

local function getAlignmentPatternPositionsCached(version)
	return ALIGN_POS[version]
end

-- ============ Reed-Solomon ============

local function reedSolomonComputeDivisor(degree)
	local result = {}
	for i = 1, degree do result[i] = 0 end
	result[degree] = 1
	local root = 1
	for i = 0, degree - 1 do
		for j = 0, degree - 1 do
			result[j + 1] = gf_mul(result[j + 1], root)
			if j + 1 < degree then
				result[j + 1] = bxor(result[j + 1], result[j + 2])
			end
		end
		root = gf_mul(root, 2)
	end
	return result
end

-- genMul[j][factor] = gf_mul(generator[j], factor)，由 addEccAndInterleave 预计算
local function reedSolomonComputeRemainder(data, dataStart, dataLen, genMul, degree)
	local result = {}
	for i = 1, degree do result[i] = 0 end
	for i = 0, dataLen - 1 do
		local factor = bxorByte(data[dataStart + i], result[1])
		for j = 1, degree - 1 do
			result[j] = result[j + 1]
		end
		result[degree] = 0
		for j = 1, degree do
			result[j] = bxorByte(result[j], genMul[j][factor])
		end
	end
	return result
end

-- 计算 ECC 并交错（interleave）成单个字节序列，返回 rawCodewords 长度的字节数组（1-indexed）
local function addEccAndInterleave(data, version, ecl)
	local numBlocks = NUM_ERROR_CORRECTION_BLOCKS[ecl + 1][version]
	local blockEccLen = ECC_CODEWORDS_PER_BLOCK[ecl + 1][version]
	local rawCodewords = floor(getNumRawDataModulesCached(version) / 8)
	local dataLen = getNumDataCodewordsCached(version, ecl)
	local numShortBlocks = numBlocks - (rawCodewords % numBlocks)
	local shortBlockDataLen = floor(rawCodewords / numBlocks) - blockEccLen

	local rsdiv = reedSolomonComputeDivisor(blockEccLen)

	-- 预计算生成多项式系数 × 因子 的乘法表：genMul[j][f] = gf_mul(rsdiv[j], f)
	-- 避免 RS 内层循环反复查 gf_log / gf_exp
	local genMul = {}
	for j = 1, blockEccLen do
		local row = {}
		local g = rsdiv[j]
		if g == 0 then
			for f = 0, 255 do row[f] = 0 end
		else
			local glog = gf_log[g]
			for f = 0, 255 do
				row[f] = (f == 0) and 0 or gf_exp[glog + gf_log[f]]
			end
		end
		genMul[j] = row
	end

	local result = {}
	local dat = 1
	for i = 0, numBlocks - 1 do
		local datLen = shortBlockDataLen + ((i < numShortBlocks) and 0 or 1)
		local ecc = reedSolomonComputeRemainder(data, dat, datLen, genMul, blockEccLen)
		-- 交错复制数据字节
		local k = i + 1
		for j = 0, datLen - 1 do
			if j == shortBlockDataLen then
				k = k - numShortBlocks
			end
			result[k] = data[dat + j]
			k = k + numBlocks
		end
		-- 交错复制 ECC 字节
		k = dataLen + i + 1
		for j = 0, blockEccLen - 1 do
			result[k] = ecc[j + 1]
			k = k + numBlocks
		end
		dat = dat + datLen
	end
	return result
end

-- ============ 位缓冲 ============

-- 把 val 的低 numBits 位（从高位到低位）追加到字节数组 data，返回新的 bitLen
local function appendBitsToBuffer(val, numBits, data, bitLen)
	for i = numBits - 1, 0, -1 do
		local byteIdx = floor(bitLen / 8) + 1
		local bitOff = 7 - (bitLen % 8)
		local p = POW2[i + 1]
		data[byteIdx] = data[byteIdx] or 0   -- 位为 0 也必须落位，否则整字节 0x00 会留 nil 空洞
		if val >= p then
			val = val - p
			data[byteIdx] = data[byteIdx] + BIT_MASK[bitOff + 1]
		end
		bitLen = bitLen + 1
	end
	return bitLen
end

-- ============ 功能图案 ============

-- 把所有功能模块标记为 dark
local function initializeFunctionModules(mod, qrsize, version)
	fillRectangle(mod, qrsize, 6, 0, 1, qrsize)          -- 垂直定时
	fillRectangle(mod, qrsize, 0, 6, qrsize, 1)          -- 水平定时
	fillRectangle(mod, qrsize, 0, 0, 9, 9)               -- 左上 finder
	fillRectangle(mod, qrsize, qrsize - 8, 0, 8, 9)      -- 右上 finder
	fillRectangle(mod, qrsize, 0, qrsize - 8, 9, 8)      -- 左下 finder

	local alignPatPos = getAlignmentPatternPositionsCached(version)
	local numAlign = #alignPatPos
	for i = 1, numAlign do
		for j = 1, numAlign do
			if not ((i == 1 and j == 1) or (i == 1 and j == numAlign) or (i == numAlign and j == 1)) then
				fillRectangle(mod, qrsize, alignPatPos[i] - 2, alignPatPos[j] - 2, 5, 5)
			end
		end
	end

	if version >= 7 then
		fillRectangle(mod, qrsize, qrsize - 11, 0, 3, 6)
		fillRectangle(mod, qrsize, 0, qrsize - 11, 6, 3)
	end
end

-- 画出亮的（light）功能模块
local function drawLightFunctionModules(mod, qrsize, version)
	for i = 7, qrsize - 8, 2 do
		setMod(mod, qrsize, 6, i, false)
		setMod(mod, qrsize, i, 6, false)
	end

	for dy = -4, 4 do
		for dx = -4, 4 do
			local dist = abs(dx)
			if abs(dy) > dist then dist = abs(dy) end
			if dist == 2 or dist == 4 then
				setModUnbounded(mod, qrsize, 3 + dx, 3 + dy, false)
				setModUnbounded(mod, qrsize, qrsize - 4 + dx, 3 + dy, false)
				setModUnbounded(mod, qrsize, 3 + dx, qrsize - 4 + dy, false)
			end
		end
	end

	local alignPatPos = getAlignmentPatternPositionsCached(version)
	local numAlign = #alignPatPos
	for i = 1, numAlign do
		for j = 1, numAlign do
			if not ((i == 1 and j == 1) or (i == 1 and j == numAlign) or (i == numAlign and j == 1)) then
				for dy = -1, 1 do
					for dx = -1, 1 do
						setMod(mod, qrsize, alignPatPos[i] + dx, alignPatPos[j] + dy, dx == 0 and dy == 0)
					end
				end
			end
		end
	end

	if version >= 7 then
		local rem = version
		for i = 1, 12 do
			rem = bxor(rem * 2, floor(rem / 2048) * 0x1F25)
		end
		local bits = version * 4096 + rem
		for i = 0, 5 do
			for j = 0, 2 do
				local k = qrsize - 11 + j
				local bit = bits % 2
				setMod(mod, qrsize, k, i, bit == 1)
				setMod(mod, qrsize, i, k, bit == 1)
				bits = floor(bits / 2)
			end
		end
	end
end

local function drawFormatBits(ecl, mask, mod, qrsize)
	local data = FORMAT_ECC_BITS[ecl + 1] * 8 + mask
	local rem = data
	for i = 1, 10 do
		rem = bxor(rem * 2, floor(rem / 512) * 0x537)
	end
	local bits = bxor(data * 1024 + rem, 0x5412)

	for i = 0, 5 do
		setMod(mod, qrsize, 8, i, getBit(bits, i) == 1)
	end
	setMod(mod, qrsize, 8, 7, getBit(bits, 6) == 1)
	setMod(mod, qrsize, 8, 8, getBit(bits, 7) == 1)
	setMod(mod, qrsize, 7, 8, getBit(bits, 8) == 1)
	for i = 9, 14 do
		setMod(mod, qrsize, 14 - i, 8, getBit(bits, i) == 1)
	end

	for i = 0, 7 do
		setMod(mod, qrsize, qrsize - 1 - i, 8, getBit(bits, i) == 1)
	end
	for i = 8, 14 do
		setMod(mod, qrsize, 8, qrsize - 15 + i, getBit(bits, i) == 1)
	end
	setMod(mod, qrsize, 8, qrsize - 8, true)
end

-- ============ 数据模块绘制 ============

-- 用预计算的 zigzag 顺序 order 把 codewords 逐位画到数据模块。
-- order[k] = 数据模块一维索引；mod 已复制功能模块（数据模块保持 nil/light）
local function drawCodewords(codewords, rawCodewords, mod, order, orderCount)
	local maxBits = rawCodewords * 8
	local i = 0
	for k = 1, orderCount do
		if i >= maxBits then break end
		local byte = codewords[floor(i / 8) + 1]
		local dark = getBit(byte, 7 - (i % 8)) == 1
		mod[order[k]] = dark
		i = i + 1
	end
end

-- ============ 掩码 ============

-- 翻转列表里所有数据模块（XOR）。list.n 是元素个数，list[k] 是模块一维索引
local function flipMask(list, mod)
	for k = 1, list.n do
		local i = list[k]
		mod[i] = not (mod[i] == true)
	end
end

-- ============ 惩罚评分 ============

-- 扫描一条线（行或列）的 finder-penalty（连续同色 run 计数 + 1:1:3:1:1 模式检测）。
-- base 是这条线第一个模块的一维索引，step 是模块间步长（行=1，列=qrsize），
-- count 是模块数。内联 getMod、复用 runHistory、内联 finderPenalty* 展开。
local function scanLineFinderPenalty(mod, base, step, count, qrsize, runHistory)
	local result = 0
	local runColor = false
	local runX = 0
	for k = 1, 7 do runHistory[k] = 0 end

	for i = 0, count - 1 do
		local v = (mod[base + i * step] == true)
		if v == runColor then
			runX = runX + 1
			if runX == 5 then result = result + 3
			elseif runX > 5 then result = result + 1 end
		else
			-- finderPenaltyAddHistory(runX, runHistory, qrsize)
			local rl = runX
			if runHistory[1] == 0 then rl = rl + qrsize end
			runHistory[7] = runHistory[6]; runHistory[6] = runHistory[5]
			runHistory[5] = runHistory[4]; runHistory[4] = runHistory[3]
			runHistory[3] = runHistory[2]; runHistory[2] = runHistory[1]
			runHistory[1] = rl
			-- if not runColor: + finderPenaltyCountPatterns(runHistory) * 40
			if not runColor then
				local n = runHistory[2]
				if n > 0 and runHistory[3] == n and runHistory[4] == n * 3
					and runHistory[5] == n and runHistory[6] == n then
					if runHistory[1] >= n * 4 and runHistory[7] >= n then result = result + 40 end
					if runHistory[7] >= n * 4 and runHistory[1] >= n then result = result + 40 end
				end
			end
			runColor = v
			runX = 1
		end
	end

	-- finderPenaltyTerminateAndCount(runColor, runX, runHistory, qrsize) * 40
	if runColor then
		local rl = runX
		if runHistory[1] == 0 then rl = rl + qrsize end
		runHistory[7] = runHistory[6]; runHistory[6] = runHistory[5]
		runHistory[5] = runHistory[4]; runHistory[4] = runHistory[3]
		runHistory[3] = runHistory[2]; runHistory[2] = runHistory[1]
		runHistory[1] = rl
		runX = 0
	end
	do
		local rl = runX + qrsize
		if runHistory[1] == 0 then rl = rl + qrsize end
		runHistory[7] = runHistory[6]; runHistory[6] = runHistory[5]
		runHistory[5] = runHistory[4]; runHistory[4] = runHistory[3]
		runHistory[3] = runHistory[2]; runHistory[2] = runHistory[1]
		runHistory[1] = rl
	end
	local n = runHistory[2]
	if n > 0 and runHistory[3] == n and runHistory[4] == n * 3
		and runHistory[5] == n and runHistory[6] == n then
		if runHistory[1] >= n * 4 and runHistory[7] >= n then result = result + 40 end
		if runHistory[7] >= n * 4 and runHistory[1] >= n then result = result + 40 end
	end

	return result
end

local function getPenaltyScore(mod, qrsize)
	local result = 0
	local runHistory = { 0, 0, 0, 0, 0, 0, 0 }

	-- 行
	for y = 0, qrsize - 1 do
		result = result + scanLineFinderPenalty(mod, y * qrsize + 1, 1, qrsize, qrsize, runHistory)
	end

	-- 列
	for x = 0, qrsize - 1 do
		result = result + scanLineFinderPenalty(mod, x + 1, qrsize, qrsize, qrsize, runHistory)
	end

	-- 2x2 同色块
	for y = 0, qrsize - 2 do
		local base = y * qrsize + 1
		local nextBase = base + qrsize
		for x = 0, qrsize - 2 do
			local v = (mod[base + x] == true)
			if v == (mod[base + x + 1] == true)
				and v == (mod[nextBase + x] == true)
				and v == (mod[nextBase + x + 1] == true) then
				result = result + 3
			end
		end
	end

	-- 明暗平衡
	local dark = 0
	local total = qrsize * qrsize
	for i = 1, total do
		if mod[i] == true then dark = dark + 1 end
	end
	local k = floor((abs(dark * 20 - total * 10) + total - 1) / total) - 1
	result = result + k * 10

	return result
end

-- ============ 主入口 ============

-- 编码 byte 模式字符串，自动选版本与掩码。
-- 成功返回 { size = qrsize, modules = mod }，失败返回 nil。
-- modules 是一维表，读取某模块：qr.modules[y * qr.size + x + 1] == true（dark）。
local function qrEncodeByte(dataBytes, dataLen, ecl, minVersion, maxVersion)
	ecl = ecl or ECC_MEDIUM
	minVersion = minVersion or 1
	maxVersion = maxVersion or 40

	-- 1. 找最小可用版本。
	--    注意：Lua 的 for 循环变量在 break 后是 nil（不同于 C 的 for(version=...;...)），
	--    所以不能用循环变量承接结果，必须用外部局部变量 version 显式记录。
	local version = minVersion
	local dataUsedBits
	for v = minVersion, maxVersion do
		version = v
		local ccbits = numCharCountBitsCached(MODE_BYTE, version)
		if dataLen < POW2[ccbits + 1] then
			dataUsedBits = 4 + ccbits + dataLen * 8
			if dataUsedBits <= getNumDataCodewordsCached(version, ecl) * 8 then
				break
			end
		end
		if version == maxVersion then return nil end
	end

	-- 2. 在版本不变的前提下提升纠错级别
	for i = ECC_MEDIUM, ECC_HIGH do
		if dataUsedBits <= getNumDataCodewordsCached(version, i) * 8 then
			ecl = i
		end
	end

	-- 3. 构建数据字节（模式 + 长度 + 数据 + 终止符 + 填充）
	local data = {}
	local bitLen = 0
	bitLen = appendBitsToBuffer(MODE_BYTE, 4, data, bitLen)
	bitLen = appendBitsToBuffer(dataLen, numCharCountBitsCached(MODE_BYTE, version), data, bitLen)
	for i = 1, dataLen do
		bitLen = appendBitsToBuffer(dataBytes[i], 8, data, bitLen)
	end

	local dataCapacityBits = getNumDataCodewordsCached(version, ecl) * 8
	local terminatorBits = dataCapacityBits - bitLen
	if terminatorBits > 4 then terminatorBits = 4 end
	bitLen = appendBitsToBuffer(0, terminatorBits, data, bitLen)
	bitLen = appendBitsToBuffer(0, (8 - bitLen % 8) % 8, data, bitLen)

	local padByte = 0xEC
	while bitLen < dataCapacityBits do
		bitLen = appendBitsToBuffer(padByte, 8, data, bitLen)
		padByte = bxor(padByte, 0xFD)  -- 0xEC ^ 0x11
	end

	-- 4. ECC + 交错
	local codewords = addEccAndInterleave(data, version, ecl)
	local rawCodewords = floor(getNumRawDataModulesCached(version) / 8)

	-- 5. 绘制模块矩阵
	local qrsize = version * 4 + 17
	local functionModules = {}
	initializeFunctionModules(functionModules, qrsize, version)

	-- 预计算 zigzag 扫描的数据模块顺序 order（order[k] = 模块一维索引）
	local order = {}
	local orderCount = 0
	do
		local right = qrsize - 1
		while right >= 1 do
			if right == 6 then right = 5 end
			for vert = 0, qrsize - 1 do
				for j = 0, 1 do
					local x = right - j
					local upward = (floor((right + 1) / 2) % 2) == 0
					local y = upward and (qrsize - 1 - vert) or vert
					local idx = y * qrsize + x + 1
					if functionModules[idx] ~= true then
						orderCount = orderCount + 1
						order[orderCount] = idx
					end
				end
			end
			right = right - 2
		end
	end

	-- 复制功能模块到 mod（数据模块保持 nil = light）
	local mod = {}
	local size2 = qrsize * qrsize
	for i = 1, size2 do
		mod[i] = functionModules[i]
	end

	drawCodewords(codewords, rawCodewords, mod, order, orderCount)
	drawLightFunctionModules(mod, qrsize, version)

	-- 预计算每个掩码需要翻转的数据模块索引（maskFlips[m]）
	local maskFlips = {}
	for m = 0, 7 do maskFlips[m] = { n = 0 } end
	for k = 1, orderCount do
		local idx = order[k]
		local pos = idx - 1
		local y = floor(pos / qrsize)
		local x = pos - y * qrsize
		for m = 0, 7 do
			local invert
			if m == 0 then invert = (x + y) % 2 == 0
			elseif m == 1 then invert = y % 2 == 0
			elseif m == 2 then invert = x % 3 == 0
			elseif m == 3 then invert = (x + y) % 3 == 0
			elseif m == 4 then invert = (floor(x / 3) + floor(y / 2)) % 2 == 0
			elseif m == 5 then invert = (x * y % 2 + x * y % 3) == 0
			elseif m == 6 then invert = (x * y % 2 + x * y % 3) % 2 == 0
			else invert = ((x + y) % 2 + x * y % 3) % 2 == 0
			end
			if invert then
				local list = maskFlips[m]
				local n = list.n + 1
				list.n = n
				list[n] = idx
			end
		end
	end

	-- 6. 自动选掩码
	local bestMask = 0
	local minPenalty = math.huge
	for m = 0, 7 do
		flipMask(maskFlips[m], mod)
		drawFormatBits(ecl, m, mod, qrsize)
		local penalty = getPenaltyScore(mod, qrsize)
		if penalty < minPenalty then
			bestMask = m
			minPenalty = penalty
		end
		flipMask(maskFlips[m], mod)  -- 撤销（XOR 两次）
	end
	flipMask(maskFlips[bestMask], mod)
	drawFormatBits(ecl, bestMask, mod, qrsize)

	return { size = qrsize, modules = mod, ecl = ecl, mask = bestMask }
end

-- ============ 对外 API ============

-- 把字符串按 UTF-8 字节编码成 QR。
-- 成功返回 { size, modules }，失败返回 nil。
function dgsQrEncode(text)
	if type(text) ~= "string" or text == "" then return nil end
	local bytes = { string.byte(text, 1, #text) }
	return qrEncodeByte(bytes, #bytes, ECC_MEDIUM, 1, 40)
end

-- 读取 QR 结果里 (x, y) 处的模块是否为 dark（越界返回 false）
function dgsQrGetModule(qr, x, y)
	if not qr then return false end
	if x < 0 or x >= qr.size or y < 0 or y >= qr.size then return false end
	return qr.modules[y * qr.size + x + 1] == true
end
