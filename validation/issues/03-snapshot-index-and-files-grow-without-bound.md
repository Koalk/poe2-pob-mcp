# Snapshot index and files grow without bound

Snapshot creation and restore rewrite a full index and keep a full XML per snapshot. No pruning exists. Options:
1. Keep newest N snapshots per build and prune on create.
2. Cap total size on disk.
3. Manual prune command only.

Retention is a product decision.
