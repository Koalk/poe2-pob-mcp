# One slow bridge command blocks every other tool call

Host holds one lock across each bridge call (client.py:114) and PoB runs one command at a time, so a long anoint_rank or build_edit_batch delays a cheap pob_state call for its full duration. Host-only fix is not possible.

Options:
1. Progress and cancel commands for long analyses.
2. Lower default timeouts for cheap reads.
3. Return BUSY at once for read-only commands while a deferred command runs.

Decision needed on which option to pursue.
