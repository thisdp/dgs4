"""
验证 PF + 反转方案: GDI 把 PF 当 LTR 渲染 → 反转后 LTR = 正确 RTL
"""
import arabic_reshaper

tests = ["بسم", "بسم الله", "الرحيم", "ال"]

print("PF 反转策略验证")
print("=" * 70)
for text in tests:
    reshaped = arabic_reshaper.reshape(text)  # PF conversion
    reversed_ = reshaped[::-1]                 # reverse

    print(f"\n原文:        {text}")
    print(f"  CPs:       {' '.join(f'U+{ord(c):04X}' for c in text)}")
    print(f"PF (shaped): {reshaped}")
    print(f"  CPs:       {' '.join(f'U+{ord(c):04X}' for c in reshaped)}")
    print(f"PF reversed: {reversed_}")
    print(f"  CPs:       {' '.join(f'U+{ord(c):04X}' for c in reversed_)}")
    print(f"  → GDI LTR 渲染 reversed_ 后, 视觉上 = 正确 RTL: {reversed_}")

# key check: how does the reversed string look on the command line?
# the terminal is LTR too, so the reversed PF should look like correct RTL in the terminal
print("\n" + "=" * 70)
full = "بسم الله الرحمن الرحيم"
pf = arabic_reshaper.reshape(full)
pf_rev = pf[::-1]
print(f"全句原文:        {full}")
print(f"全句PF:          {pf}")
print(f"全句PF reversed:  {pf_rev}")
print(f"→ 在 LTR 终端中, reversed 版本应该看起来是正确的 RTL 顺序")
