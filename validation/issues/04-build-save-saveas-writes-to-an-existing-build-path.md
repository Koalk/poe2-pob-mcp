# build_save(saveAs) writes to an existing build path without a check

build_save with saveAs sets the file path from the name and calls SaveDBFile with no existence check and no overwrite flag. Whether PoB itself refuses or overwrites an existing file is unverified.

Options:
1. Refuse with a FILE_EXISTS-style error unless an overwrite flag is passed (matches character_import and build_export_game).
2. Keep current behaviour and document it.

Verify PoB's SaveDBFile behaviour first.
