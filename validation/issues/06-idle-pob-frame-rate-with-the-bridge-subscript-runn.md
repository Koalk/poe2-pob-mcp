# Idle PoB frame rate with the bridge subscript running

The bridge header says a live subscript stops PoB from skipping frames when the window is idle or minimised. The mechanism is in PoB's C++ and not in this repo, and idle CPU has not been measured.

Options:
1. Measure idle CPU with the bridge on and off first (60 s sample on Windows).
2. If material, disable frame skipping only while a Defer is pending.
3. Accept the cost and document it.
