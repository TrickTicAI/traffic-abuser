# World 2, "Dry Run"

One file per level, `<nn>_<name>.gd`, built from
`the level design notes`.

Each level here has its own suite line, `level/w2/test_<nn>_<name>` (see
`tests/level/w2/level_proof.gd`): the validator on Easy, Standard and Brutal
and a bot finish in the real game with scenery on. The sweeps over every
level (`level/test_levels`, `level/test_bot`) leave this folder out, so they
do not grow with World 2.
