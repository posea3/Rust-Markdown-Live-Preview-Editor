//! Stable logical indices without repeatedly relocating large first-pass trees.
//! The first allocation keeps Vec's small-input path. Fifteen inline descriptors
//! cover midpoint growth segments; exhaustion returns permanently to one Vec.

use std::ops::{Index, IndexMut};

pub(super) struct Nodes<T, const START: usize = 16384, const TAILS: usize = 15> {
    first: Vec<T>,
    tails: [Vec<T>; TAILS],
    len: usize,
    capacity: usize,
    base: usize,
    tail_count: usize,
    segmentable: bool,
}

impl<T, const START: usize, const TAILS: usize> Nodes<T, START, TAILS> {
    pub(super) fn with_capacity(capacity: usize, segmentable: bool) -> Self {
        let first = Vec::with_capacity(capacity);
        Self {
            capacity: first.capacity(),
            first,
            tails: std::array::from_fn(|_| Vec::new()),
            len: 0,
            base: 0,
            tail_count: 0,
            segmentable,
        }
    }

    pub(super) fn len(&self) -> usize {
        self.len
    }
    pub(super) fn capacity(&self) -> usize {
        self.capacity
    }
    pub(super) fn as_ptr(&self) -> *const T {
        self.first.as_ptr()
    }

    pub(super) fn reserve_exact(&mut self, additional: usize) {
        let target = self
            .len
            .checked_add(additional)
            .expect("node capacity overflow");
        if target <= self.capacity {
            return;
        }
        let can_segment = self.segmentable
            && TAILS != 0
            && self.len == self.capacity
            && super::midpoint_capacity(self.capacity) == Some(target)
            && self.tail_count < TAILS
            && (self.base != 0 || (self.capacity >= START && self.capacity.is_power_of_two()));
        if can_segment {
            let tail = Vec::with_capacity(target - self.capacity);
            if self.base == 0 {
                self.base = self.capacity;
            }
            self.capacity += tail.capacity();
            self.tails[self.tail_count] = tail;
            self.tail_count += 1;
        } else if self.base == 0 {
            self.first.reserve_exact(additional);
            self.capacity = self.first.capacity();
        } else {
            self.flatten(target);
        }
    }

    fn flatten(&mut self, capacity: usize) {
        let mut joined = Vec::with_capacity(capacity);
        joined.append(&mut self.first);
        for tail in &mut self.tails {
            joined.append(tail);
            *tail = Vec::new();
        }
        self.first = joined;
        self.capacity = self.first.capacity();
        self.base = 0;
        self.tail_count = 0;
        self.segmentable = false;
    }

    fn slot(&self, index: usize) -> (usize, usize) {
        debug_assert!(self.base != 0 && index >= self.base);
        let power = index.ilog2();
        let start = 1usize << power;
        let midpoint = start + start / 2;
        let half = usize::from(index >= midpoint);
        (
            2 * (power - self.base.ilog2()) as usize + half,
            index - start - half * (start / 2),
        )
    }

    pub(super) fn push(&mut self, value: T) {
        if self.base == 0 {
            self.first.push(value);
            self.capacity = self.first.capacity();
        } else if self.len < self.first.capacity() {
            self.first.push(value);
        } else {
            if self.len == self.capacity {
                self.flatten(
                    self.capacity
                        .checked_mul(2)
                        .expect("node capacity overflow"),
                );
                self.first.push(value);
            } else {
                let (slot, offset) = self.slot(self.len);
                debug_assert_eq!(self.tails[slot].len(), offset);
                debug_assert!(self.tails[slot].len() < self.tails[slot].capacity());
                self.tails[slot].push(value);
            }
        }
        self.len += 1;
    }

    pub(super) fn pop(&mut self) -> Option<T> {
        if self.len == 0 {
            return None;
        }
        let index = self.len - 1;
        let value = if index < self.first.len() {
            self.first.pop()
        } else {
            let (slot, _) = self.slot(index);
            self.tails[slot].pop()
        };
        self.len -= 1;
        value
    }
}

impl<T: Clone, const START: usize, const TAILS: usize> Clone for Nodes<T, START, TAILS> {
    fn clone(&self) -> Self {
        let mut cloned = Self::with_capacity(self.len, self.segmentable);
        cloned.first.extend(
            self.first
                .iter()
                .chain(self.tails.iter().flatten())
                .cloned(),
        );
        cloned.len = self.len;
        cloned
    }
}

impl<T, const START: usize, const TAILS: usize> Index<usize> for Nodes<T, START, TAILS> {
    type Output = T;
    fn index(&self, index: usize) -> &T {
        if index < self.first.len() {
            &self.first[index]
        } else {
            assert!(index < self.len, "node index out of bounds");
            let (slot, offset) = self.slot(index);
            &self.tails[slot][offset]
        }
    }
}

impl<T, const START: usize, const TAILS: usize> IndexMut<usize> for Nodes<T, START, TAILS> {
    fn index_mut(&mut self, index: usize) -> &mut T {
        if index < self.first.len() {
            &mut self.first[index]
        } else {
            assert!(index < self.len, "node index out of bounds");
            let (slot, offset) = self.slot(index);
            &mut self.tails[slot][offset]
        }
    }
}
