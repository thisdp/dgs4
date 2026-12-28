--[[
================================================================================
DGS4 QR Code generator (pure Lua, no bit-operation dependency)
================================================================================

Ported from the C version of Nayuki QR-Code-generator (MIT License)
https://github.com/nayuki/QR-Code-generator
Local files for reference: QRCode/qrcodegen.c / QRCode/qrcodegen.h

Why write it by hand instead of compiling C: the MTA client is a Lua VM and cannot load C libraries directly; and MTA's
Lua 5.1 has no bit / bit32 library (measured: type(bit)==nil, type(bit32)==nil),
so every bit operation here is replaced by arithmetic + lookup tables:

  · GF(256) multiply    → precomputed log/exp tables (generator 0x02, modulus 0x11D)
  · XOR                 → precomputed 4/8-bit XOR tables (bxorByte looks up directly, bxor byte by byte)
  · bit read (x>>i)&1   → floor(x / 2^i) % 2
  · left shift x<<k / right shift → x * 2^k / floor(x / 2^k)

The module matrix uses the flat table modules[y*qrsize + x + 1] = true/false (true=dark). This is
a direct replacement for the C uint8 bitmap (1 bit per module), naturally avoiding bitmap bit operations.

[Performance optimizations (compared with the initial per-bit implementation)]
  · xor4/xor8 lookup tables replace per-bit XOR (bxor drops from O(bits) to O(bytes))
  · RAW_MODULES / DATA_CODEWORDS / CHAR_COUNT_BITS / ALIGN_POS cache capacity and alignment
  · Reed-Solomon inner loop uses a precomputed genMul[j][factor] table, removing repeated gf_log/gf_exp lookups
  · appendBitsToBuffer uses POW2 / BIT_MASK tables instead of 2^i and per-bit getBit
  · drawCodewords precomputes the zigzag data-module order order, removing per-module function checks
  · masks use the maskFlips flip-list + flipMask, removing 8 full-matrix applyMask scans
  · getPenaltyScore inlines getMod, reuses runHistory, and unifies rows/columns into scanLineFinderPenalty

Supports: byte mode (UTF-8 bytes), 4 error correction levels (L/M/Q/H), automatic version 1-40 selection,
automatic mask selection (8 masks + penalty scoring).
================================================================================
]]

-- ============ Bit operation helpers (lookup-table optimization) ============

local floor = math.floor
local abs = math.abs

-- Powers of 2 table: POW2[i+1] = 2^i (i ∈ 0..31)
local POW2 = {}
for i = 0, 31 do POW2[i + 1] = 2^i end

-- Bit mask table: BIT_MASK[bitOff+1] = 2^bitOff (bitOff ∈ 0..7, counted from the byte's MSB)
-- bitOff=0 → 1 (LSB) ... bitOff=7 → 128 (MSB). Note: [ascending], aligned with 2^bitOff.
local BIT_MASK = { 1, 2, 4, 8, 16, 32, 64, 128 }

-- 4-bit XOR table: xor4[a*16 + b + 1] = a xor b (built once, 256 entries)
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

-- 8-bit XOR table: xor8[a*256 + b + 1] = a xor b (built once, 65536 entries)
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

-- 8-bit XOR (a single byte)
local function bxorByte(a, b)
	return xor8[a * 256 + b + 1]
end

-- General XOR (any non-negative integer, table lookup byte by byte)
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

-- Get bit i of x (i starts at 0, the lowest bit)
local function getBit(x, i)
	return floor(x / POW2[i + 1]) % 2
end

-- ============ GF(256) tables (generator 0x02, irreducible polynomial 0x11D) ============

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

-- ============ Error correction level / mode constants ============

local ECC_LOW, ECC_MEDIUM, ECC_QUARTILE, ECC_HIGH = 0, 1, 2, 3
local MODE_BYTE = 0x4

-- Error correction codewords per block (ecl+1 rows, version used directly as index, 1-40)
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

-- Number of error correction blocks (ecl+1 rows, version used directly as index)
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

-- 2-bit encoding of the error correction level in format information (LOW/MEDIUM/QUARTILE/HIGH → 1/0/3/2)
local FORMAT_ECC_BITS = { 1, 0, 3, 2 }

-- ============ Module matrix reads/writes ============

-- mod is a flat table, mod[y*qrsize + x + 1] = true (dark) / nil or false (light)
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

-- ============ Capacity calculation ============

-- Total number of data bits after removing function modules (including remainder bits, may not be a multiple of 8)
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

-- Bit width of the character count field in byte mode
local function numCharCountBits(mode, version)
	local i = floor((version + 7) / 17) + 1
	local BYTE_BITS = { 8, 16, 16 }
	return BYTE_BITS[i]
end

-- Caches: RAW_MODULES[v] / DATA_CODEWORDS[ecl+1][v] / CHAR_COUNT_BITS[v] (versions 1-40)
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

-- ============ Alignment pattern positions ============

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

-- genMul[j][factor] = gf_mul(generator[j], factor), precomputed by addEccAndInterleave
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

-- Compute ECC and interleave into a single byte sequence; returns a byte array of length rawCodewords (1-indexed)
local function addEccAndInterleave(data, version, ecl)
	local numBlocks = NUM_ERROR_CORRECTION_BLOCKS[ecl + 1][version]
	local blockEccLen = ECC_CODEWORDS_PER_BLOCK[ecl + 1][version]
	local rawCodewords = floor(getNumRawDataModulesCached(version) / 8)
	local dataLen = getNumDataCodewordsCached(version, ecl)
	local numShortBlocks = numBlocks - (rawCodewords % numBlocks)
	local shortBlockDataLen = floor(rawCodewords / numBlocks) - blockEccLen

	local rsdiv = reedSolomonComputeDivisor(blockEccLen)

	-- Precompute the multiplication table of generator polynomial coefficients × factor: genMul[j][f] = gf_mul(rsdiv[j], f)
	-- Avoid repeated gf_log / gf_exp lookups in the RS inner loop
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
		-- Interleave-copy data bytes
		local k = i + 1
		for j = 0, datLen - 1 do
			if j == shortBlockDataLen then
				k = k - numShortBlocks
			end
			result[k] = data[dat + j]
			k = k + numBlocks
		end
		-- Interleave-copy ECC bytes
		k = dataLen + i + 1
		for j = 0, blockEccLen - 1 do
			result[k] = ecc[j + 1]
			k = k + numBlocks
		end
		dat = dat + datLen
	end
	return result
end

-- ============ Bit buffer ============

-- Append the low numBits bits of val (high bit first) to byte array data; returns the new bitLen
local function appendBitsToBuffer(val, numBits, data, bitLen)
	for i = numBits - 1, 0, -1 do
		local byteIdx = floor(bitLen / 8) + 1
		local bitOff = 7 - (bitLen % 8)
		local p = POW2[i + 1]
		data[byteIdx] = data[byteIdx] or 0   -- A 0 bit must also be placed, otherwise a whole 0x00 byte leaves a nil hole
		if val >= p then
			val = val - p
			data[byteIdx] = data[byteIdx] + BIT_MASK[bitOff + 1]
		end
		bitLen = bitLen + 1
	end
	return bitLen
end

-- ============ Function patterns ============

-- Mark all function modules as dark
local function initializeFunctionModules(mod, qrsize, version)
	fillRectangle(mod, qrsize, 6, 0, 1, qrsize)          -- Vertical timing
	fillRectangle(mod, qrsize, 0, 6, qrsize, 1)          -- Horizontal timing
	fillRectangle(mod, qrsize, 0, 0, 9, 9)               -- top-left finder
	fillRectangle(mod, qrsize, qrsize - 8, 0, 8, 9)      -- top-right finder
	fillRectangle(mod, qrsize, 0, qrsize - 8, 9, 8)      -- bottom-left finder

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

-- Draw the light function modules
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

-- ============ Data module drawing ============

-- Draw codewords bit by bit into the data modules using the precomputed zigzag order order.
-- order[k] = flat index of a data module; mod has function modules copied (data modules stay nil/light)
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

-- ============ Masking ============

-- Flip all data modules in the list (XOR). list.n is the element count, list[k] is a flat module index
local function flipMask(list, mod)
	for k = 1, list.n do
		local i = list[k]
		mod[i] = not (mod[i] == true)
	end
end

-- ============ Penalty score ============

-- Scan one line (row or column) for finder penalty (same-color run counting + 1:1:3:1:1 pattern detection).
-- base is the flat index of the line's first module, step is the stride between modules (row=1, column=qrsize),
-- count is the number of modules. getMod is inlined, runHistory reused, finderPenalty* expansions inlined.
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

	-- rows
	for y = 0, qrsize - 1 do
		result = result + scanLineFinderPenalty(mod, y * qrsize + 1, 1, qrsize, qrsize, runHistory)
	end

	-- columns
	for x = 0, qrsize - 1 do
		result = result + scanLineFinderPenalty(mod, x + 1, qrsize, qrsize, qrsize, runHistory)
	end

	-- 2x2 same-color blocks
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

	-- dark/light balance
	local dark = 0
	local total = qrsize * qrsize
	for i = 1, total do
		if mod[i] == true then dark = dark + 1 end
	end
	local k = floor((abs(dark * 20 - total * 10) + total - 1) / total) - 1
	result = result + k * 10

	return result
end

-- ============ Main entry ============

-- Encode a byte-mode string, choosing version and mask automatically.
-- Returns { size = qrsize, modules = mod } on success, nil on failure.
-- modules is a flat table; read a module with qr.modules[y * qr.size + x + 1] == true (dark).
local function qrEncodeByte(dataBytes, dataLen, ecl, minVersion, maxVersion)
	ecl = ecl or ECC_MEDIUM
	minVersion = minVersion or 1
	maxVersion = maxVersion or 40

	-- 1. Find the smallest usable version.
	--    Note: Lua's for loop variable is nil after break (unlike C's for(version=...;...)),
	--    so the loop variable cannot carry the result; an outer local version must record it explicitly.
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

	-- 2. Raise the error correction level while keeping the version
	for i = ECC_MEDIUM, ECC_HIGH do
		if dataUsedBits <= getNumDataCodewordsCached(version, i) * 8 then
			ecl = i
		end
	end

	-- 3. Build the data bytes (mode + length + data + terminator + padding)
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

	-- 4. ECC + interleave
	local codewords = addEccAndInterleave(data, version, ecl)
	local rawCodewords = floor(getNumRawDataModulesCached(version) / 8)

	-- 5. Draw the module matrix
	local qrsize = version * 4 + 17
	local functionModules = {}
	initializeFunctionModules(functionModules, qrsize, version)

	-- Precompute the zigzag data-module order order (order[k] = flat module index)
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

	-- Copy function modules into mod (data modules stay nil = light)
	local mod = {}
	local size2 = qrsize * qrsize
	for i = 1, size2 do
		mod[i] = functionModules[i]
	end

	drawCodewords(codewords, rawCodewords, mod, order, orderCount)
	drawLightFunctionModules(mod, qrsize, version)

	-- Precompute the data module indices to flip for each mask (maskFlips[m])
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

	-- 6. Choose the mask automatically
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
		flipMask(maskFlips[m], mod)  -- Undo (XOR twice)
	end
	flipMask(maskFlips[bestMask], mod)
	drawFormatBits(ecl, bestMask, mod, qrsize)

	return { size = qrsize, modules = mod, ecl = ecl, mask = bestMask }
end

-- ============ Public API ============

-- Encode a string as a QR code from its UTF-8 bytes.
-- Returns { size, modules } on success, nil on failure.
function dgsQrEncode(text)
	if type(text) ~= "string" or text == "" then return nil end
	local bytes = { string.byte(text, 1, #text) }
	return qrEncodeByte(bytes, #bytes, ECC_MEDIUM, 1, 40)
end

-- Read whether the module at (x, y) in a QR result is dark (returns false when out of bounds)
function dgsQrGetModule(qr, x, y)
	if not qr then return false end
	if x < 0 or x >= qr.size or y < 0 or y >= qr.size then return false end
	return qr.modules[y * qr.size + x + 1] == true
end
