use super::*;

#[test]
fn census_accounts_for_every_midpoint_growth_and_bounds_relocation() {
    let mut tree = Tree::<Item>::with_capacity(128);
    for n in 0..4096 {
        tree.create_node(Item {
            start: n,
            end: n + 1,
            ..Item::default()
        });
    }
    let c = tree.growth_profile();
    assert_eq!(c.initial_capacity, 128);
    assert_eq!(c.final_capacity, 6144);
    assert_eq!(c.growth_calls, 11);
    assert_eq!(c.live_nodes_at_growth, 14016);
    assert_eq!(
        c.requested_capacity_bytes,
        6144 * size_of::<Node<Item>>() as u64
    );
    assert!(c.address_changes <= c.growth_calls);
    assert!(c.relocated_live_bytes <= c.live_nodes_at_growth * c.node_bytes);
    assert!(!c.overflowed);
}
