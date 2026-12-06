//! Opt-in growth-operation census; relocated live bytes are an upper bound,
//! not physical allocator copies or CPU time. Timers perturb this build only.
#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub struct GrowthProfile {
    pub node_bytes: u64,
    pub initial_capacity: u64,
    pub final_capacity: u64,
    pub nodes: u64,
    pub growth_calls: u64,
    pub address_changes: u64,
    pub live_nodes_at_growth: u64,
    pub relocated_live_bytes: u64,
    pub requested_capacity_bytes: u64,
    pub initial_wall_ns: u64,
    pub growth_wall_ns: u64,
    pub reserve_call_wall_ns: u64,
    pub push_call_wall_ns: u64,
    pub overflowed: bool,
}
impl GrowthProfile {
    pub(crate) fn phases(&mut self, reserve: u128, push: u128) {
        let reserve = self.nanos(reserve);
        let push = self.nanos(push);
        self.add(|s| &mut s.reserve_call_wall_ns, reserve);
        self.add(|s| &mut s.push_call_wall_ns, push);
    }
    pub(crate) fn initial(capacity: usize, node_bytes: usize, wall: u128) -> Self {
        let mut result = Self {
            node_bytes: node_bytes as u64,
            initial_capacity: capacity as u64,
            final_capacity: capacity as u64,
            ..Self::default()
        };
        result.requested_capacity_bytes = result.product(capacity as u64, node_bytes as u64);
        result.initial_wall_ns = result.nanos(wall);
        result
    }
    fn product(&mut self, a: u64, b: u64) -> u64 {
        a.checked_mul(b).unwrap_or_else(|| {
            self.overflowed = true;
            u64::MAX
        })
    }
    fn nanos(&mut self, ns: u128) -> u64 {
        u64::try_from(ns).unwrap_or_else(|_| {
            self.overflowed = true;
            u64::MAX
        })
    }
    fn add(&mut self, field: fn(&mut Self) -> &mut u64, value: u64) {
        let slot = field(self);
        if let Some(sum) = slot.checked_add(value) {
            *slot = sum;
        } else {
            *slot = u64::MAX;
            self.overflowed = true;
        }
    }
    pub(crate) fn growth(&mut self, live: usize, capacity: usize, moved: bool, wall: u128) {
        self.add(|s| &mut s.growth_calls, 1);
        self.add(|s| &mut s.live_nodes_at_growth, live as u64);
        if moved {
            self.add(|s| &mut s.address_changes, 1);
            let bytes = self.product(live as u64, self.node_bytes);
            self.add(|s| &mut s.relocated_live_bytes, bytes);
        }
        let bytes = self.product(capacity as u64, self.node_bytes);
        self.requested_capacity_bytes = bytes;
        self.final_capacity = capacity as u64;
        let ns = self.nanos(wall);
        self.add(|s| &mut s.growth_wall_ns, ns);
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn explicit_reserve_and_push_calls_are_separate_saturating_wall_observations() {
        let mut p = GrowthProfile::initial(128, 48, 1);
        p.phases(7, 3);
        p.phases(11, 5);
        assert_eq!((p.reserve_call_wall_ns, p.push_call_wall_ns), (18, 8));
        p.phases(u128::MAX, 0);
        assert!(p.overflowed);
        assert_eq!(p.reserve_call_wall_ns, u64::MAX);
    }
    #[test]
    fn relocation_distinguishes_in_place_and_marks_overflow() {
        let mut p = GrowthProfile::initial(128, 48, 7);
        p.growth(128, 192, false, 10);
        p.growth(192, 256, true, 20);
        assert_eq!(
            (p.growth_calls, p.address_changes, p.relocated_live_bytes),
            (2, 1, 192 * 48)
        );
        assert_eq!(p.growth_wall_ns, 30);
        p.live_nodes_at_growth = u64::MAX;
        p.growth(1, 256, true, u128::MAX);
        assert!(p.overflowed);
        assert_eq!(p.live_nodes_at_growth, u64::MAX);
        assert_eq!(p.growth_wall_ns, u64::MAX);
    }
}
