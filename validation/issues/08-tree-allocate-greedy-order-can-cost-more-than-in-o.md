# tree_allocate: greedy order can cost more than in-order, and a naive pass doubles rebuilds

The docstring says the greedy plan never costs more than allocating in the given order. A Python model of the path semantics found 110 of 20,000 random graphs where greedy costs more (minimal case: greedy 5, in-order 4). The in-order pass that computes pointsSavedBySharingPaths also runs in preview mode and doubles full rebuilds (2T+1 versus T).

Options:
1. Drop the 'never costs more' claim from the docstring; keep greedy; compute the naive pass only when pointsSavedBySharingPaths is requested.
2. Compute both orders and keep the cheaper (about 2x work).
3. Remove pointsSavedBySharingPaths (output field change).

Decision needed on the output field and the docstring claim.
