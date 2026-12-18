class_name Num
extends RefCounted
## Whole numbers written short: 1.5K, 2.0M, 3.0B (billions stay billions, however many).


static func short(n: int) -> String:
	if n < 1000:
		return str(n)
	if n < 1_000_000:
		return "%.1fK" % (n / 1e3)
	if n < 1_000_000_000:
		return "%.1fM" % (n / 1e6)
	return "%.1fB" % (n / 1e9)
