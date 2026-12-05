use super::*;

#[test]
fn midpoint_growth_checks_unrepresentable_ceilings() {
    assert_eq!(midpoint_capacity(0), Some(1));
    assert_eq!(midpoint_capacity(127), Some(128));
    assert_eq!(midpoint_capacity(128), Some(192));
    assert_eq!(midpoint_capacity(192), Some(256));
    assert_eq!(midpoint_capacity(usize::MAX), None);
    assert_eq!(midpoint_capacity(usize::MAX / 2 + 1), None);
}

#[test]
fn midpoint_growth_bounds_capacity_and_preserves_every_index() {
    let mut tree = Tree::<Item>::with_capacity(128);
    for n in 1..=4096 {
        let ix = tree.create_node(Item {
            start: n,
            end: n + 1,
            ..Item::default()
        });
        assert_eq!(ix.get(), n);
        assert_eq!((tree[ix].item.start, tree[ix].item.end), (n, n + 1));
        assert!(tree.nodes.capacity() >= n + 1);
        assert!(tree.nodes.capacity() <= (n + 1).max(128).next_power_of_two());
        if n == 128 {
            assert_eq!(tree.nodes.capacity(), 192);
        }
        if n == 192 {
            assert_eq!(tree.nodes.capacity(), 256);
        }
        if n == 256 {
            assert_eq!(tree.nodes.capacity(), 384);
        }
    }
    for n in 1..=4096 {
        assert_eq!(tree[TreeIndex::new(n)].item.start, n);
    }
}

#[cfg(feature = "mdedit-storage-profiling")]
#[test]
fn legacy_growth_retains_the_original_power_of_two_policy() {
    crate::mdedit_storage::with_baseline(true, || {
        let mut tree = Tree::<Item>::with_capacity(128);
        for _ in 0..128 {
            tree.create_node(Item::default());
        }
        assert_eq!(tree.nodes.capacity(), 256);
    });
}
