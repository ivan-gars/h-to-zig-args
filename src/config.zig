pub const KB = 1024;
pub const MB = 1024 * KB;
pub const MAIN_ALLOC_SIZE = 10 * MB;

pub const DEBUG_TEST = true;
pub const DBG_STARTER_FN = " glMap2f";
pub const ARG_PATH_HEADER_DEFAULT: []const u8 = "tmp.json";
const ARGS_DUPES_MAX = 3;
pub const ARGS_COUNT_MAX = 20 * ARGS_DUPES_MAX; //up to 20 arguments up to 3 dupes each sounds reasonable
