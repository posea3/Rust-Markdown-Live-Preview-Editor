use super::nodes::Nodes;
use std::cell::RefCell;
use std::rc::Rc;

fn append<T, const START: usize, const TAILS: usize>(nodes: &mut Nodes<T, START, TAILS>, value: T) {
    if nodes.len() == nodes.capacity() {
        nodes.reserve_exact(super::midpoint_capacity(nodes.len()).unwrap() - nodes.len());
    }
    nodes.push(value);
}

#[test]
fn segment_boundaries_preserve_capacity_indices_and_mutation() {
    let mut nodes = Nodes::<usize, 8, 3>::with_capacity(4, true);
    for n in 0usize..100 {
        append(&mut nodes, n);
        assert_eq!(nodes.len(), n + 1);
        assert!(nodes.capacity() <= (n + 1).max(4).next_power_of_two());
        for i in 0..=n {
            assert_eq!(nodes[i], i);
        }
    }
    for i in 0..100 {
        nodes[i] += 1000;
    }
    for i in (0..100).rev() {
        assert_eq!(nodes.pop(), Some(i + 1000));
    }
    assert_eq!(nodes.pop(), None);
    for i in 0..100 {
        append(&mut nodes, i);
    }
    for i in 0..100 {
        assert_eq!(nodes[i], i);
    }
}

#[test]
fn tails_avoid_relocation_then_exhaust_once_without_losing_values() {
    let mut nodes = Nodes::<usize, 8, 3>::with_capacity(8, true);
    for i in 0..8 {
        append(&mut nodes, i);
    }
    let first = nodes.as_ptr();
    for i in 8..24 {
        append(&mut nodes, i);
        assert_eq!(nodes.as_ptr(), first);
    }
    assert_eq!(nodes.capacity(), 24);
    append(&mut nodes, 24);
    assert_eq!(nodes.capacity(), 32);
    assert_ne!(nodes.as_ptr(), first);
    for i in 25..100 {
        append(&mut nodes, i);
    }
    for i in 0..100 {
        assert_eq!(nodes[i], i);
    }
}

#[test]
fn pop_and_reuse_cross_each_retained_segment_without_growing() {
    let mut nodes = Nodes::<usize, 8, 3>::with_capacity(8, true);
    for i in 0..23 {
        append(&mut nodes, i);
    }
    let first = nodes.as_ptr();
    for i in (0..23).rev() {
        assert_eq!(nodes.pop(), Some(i));
    }
    assert_eq!(nodes.pop(), None);
    for i in 0..24 {
        nodes.push(i + 10);
        assert_eq!(nodes.as_ptr(), first);
    }
    assert_eq!(nodes.capacity(), 24);
    for i in 0..24 {
        assert_eq!(nodes[i], i + 10);
    }
}

#[derive(Clone)]
struct Owned {
    id: usize,
    drops: Rc<RefCell<Vec<usize>>>,
}
impl Drop for Owned {
    fn drop(&mut self) {
        self.drops.borrow_mut().push(self.id);
    }
}

#[test]
fn owned_clone_and_drop_are_independent_across_tails_and_fallback() {
    for count in [9, 13, 23, 25, 40] {
        let drops = Rc::new(RefCell::new(Vec::new()));
        let mut nodes = Nodes::<Owned, 8, 3>::with_capacity(8, true);
        for id in 0..count {
            append(
                &mut nodes,
                Owned {
                    id,
                    drops: drops.clone(),
                },
            );
        }
        let mut cloned = nodes.clone();
        assert_eq!(cloned.capacity(), count);
        assert_ne!(nodes.as_ptr(), cloned.as_ptr());
        append(
            &mut cloned,
            Owned {
                id: count,
                drops: drops.clone(),
            },
        );
        for id in 0..count {
            assert_eq!(cloned[id].id, id);
        }
        drop(nodes);
        assert_eq!(&*drops.borrow(), &(0..count).collect::<Vec<_>>());
        drop(cloned);
        assert_eq!(&drops.borrow()[count..], &(0..=count).collect::<Vec<_>>());
    }
}

#[test]
fn production_threshold_retains_first_backing_and_fits_combined_scratch_budget() {
    let mut nodes = Nodes::<usize>::with_capacity(128, true);
    for i in 0..16384 {
        append(&mut nodes, i);
    }
    let first = nodes.as_ptr();
    for i in 16384..65537 {
        append(&mut nodes, i);
        assert_eq!(nodes.as_ptr(), first);
    }
    for i in 0..65537 {
        assert_eq!(nodes[i], i);
    }
    if usize::BITS == 64 {
        assert!(
            std::mem::size_of::<Nodes<usize>>() - std::mem::size_of::<Vec<usize>>() + 3584 <= 4096
        );
    }
}

#[test]
fn disabled_zero_tail_and_non_power_initial_capacity_keep_contiguous_contract() {
    for enabled in [true, false] {
        let mut nodes = Nodes::<usize, 8, 0>::with_capacity(7, enabled);
        for i in 0..100 {
            append(&mut nodes, i);
        }
        for i in 0..100 {
            assert_eq!(nodes[i], i);
        }
    }
    let mut empty = Nodes::<usize, 8, 3>::with_capacity(0, false);
    empty.push(7);
    assert_eq!(empty[0], 7);
    assert!(empty.capacity() >= 1);
}

#[test]
#[should_panic]
fn indexing_unused_tail_capacity_panics() {
    let mut nodes = Nodes::<usize, 8, 3>::with_capacity(8, true);
    for i in 0..9 {
        append(&mut nodes, i);
    }
    let _ = nodes[9];
}
