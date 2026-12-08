use std::{hint::black_box, time::{Duration, Instant}};
#[inline(never)]
fn grow_and_copy(seed: usize) -> usize {
    let mut values = Vec::new();
    for i in 0..4096 { values.push(black_box(i ^ seed)); }
    let copy = black_box(values.clone());
    black_box(copy.iter().fold(0_usize, |sum, n| sum.wrapping_add(*n)))
}
fn main() {
    println!("READY,{}", std::process::id());
    let start = Instant::now();
    let mut value = 0;
    while start.elapsed() < Duration::from_secs(12) { value = grow_and_copy(value); }
    println!("DONE,{value}");
}
