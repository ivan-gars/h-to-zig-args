pub const Bounds = struct { start: usize, end: usize };
pub const NamelessStore = struct {
    bounds: Bounds,
    replacementIndex: usize,
};
