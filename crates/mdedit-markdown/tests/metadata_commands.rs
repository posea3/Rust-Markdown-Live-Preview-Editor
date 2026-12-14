#![cfg(feature = "consumer-kernel")]
#[path = "../examples/support/metadata_kernel.rs"]
mod kernel;

#[test]
fn cpu_and_allocator_commands_reject_ambiguous_or_wrong_work_before_preparation() {
    fn args(values: &[&str]) -> Vec<String> {
        values.iter().map(|v| (*v).into()).collect()
    }
    let (name, route, repeat) =
        kernel::cpu_arguments(&args(&["mixed-1mb", "assemble", "optimized", "64"])).unwrap();
    assert_eq!(
        (name, route, repeat),
        ("mixed-1mb", kernel::Route::Assemble, 64)
    );
    for bad in [
        vec![],
        vec!["mixed-1mb", "assemble", "optimized"],
        vec!["mixed-1mb", "Assemble", "optimized", "64"],
        vec!["mixed-1mb", "assemble", "baseline", "64"],
        vec!["mixed-1mb", "assemble", "optimized", "0"],
        vec!["mixed-1mb", "assemble", "optimized", "128"],
        vec!["mixed-1mb", "assemble", "optimized", "064"],
        vec!["single-line", "assemble", "optimized", "64"],
        vec!["mixed-10mb", "drop", "optimized", "8"],
        vec!["mixed-1mb", "clone", "optimized", "-1"],
    ] {
        assert!(kernel::cpu_arguments(&args(&bad)).is_err(), "{bad:?}");
    }
    assert_eq!(
        kernel::request_arguments(&args(&["single-line", "optimized", "1"])),
        Ok("single-line")
    );
    for bad in [
        vec!["mixed-1mb", "optimized", "0"],
        vec!["mixed-1mb", "optimized", "01"],
        vec!["mixed-1mb", "cpu", "1"],
        vec!["missing", "optimized", "1"],
    ] {
        assert!(kernel::request_arguments(&args(&bad)).is_err(), "{bad:?}");
    }
}
