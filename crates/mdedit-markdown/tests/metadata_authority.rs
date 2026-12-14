#![cfg(feature = "consumer-kernel")]
#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;
#[path = "../examples/support/metadata_kernel.rs"]
mod kernel;
#[path = "../examples/support/metadata_reference.rs"]
mod reference;
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, profile_metadata_inputs,
};

#[test]
fn independent_reference_events_bind_ranges_fields_source_representation_and_nine_fixtures() {
    let mut csv = "fixture,metadata_count,metadata_fingerprint,borrowed,inlined,boxed,input_bytes,boxed_nodes,text_bytes,assemble_batch,assemble_digest,transfer_batch,transfer_digest,clone_batch,clone_digest,drop_batch,drop_digest\n".to_owned();
    for name in [
        "mixed-10kb",
        "mixed-100kb",
        "mixed-1mb",
        "mixed-10mb",
        "single-line",
        "metadata-dense",
        "metadata-scalars",
        "deep-single",
        "deep-wide",
    ] {
        let fixture = fixture::Fixture::from_name(name).unwrap();
        assert_eq!(fixture.name(), name);
        let source = fixture.source();
        let authority = reference::Reference::from_source(&source);
        let inputs = profile_metadata_inputs(&source);
        let actual = kernel::shape(&inputs);
        assert_eq!(actual.count, authority.count(), "{name}: count");
        assert_eq!(
            actual.fingerprint,
            authority.fingerprint(1),
            "{name}: fields/ranges"
        );
        assert_eq!(
            actual.input_census, authority.input_census,
            "{name}: CowStr representation"
        );
        assert_eq!(actual.boxed, authority.boxed, "{name}: metadata boxes");
        assert_eq!(
            actual.text_bytes, authority.text_bytes,
            "{name}: text bytes"
        );
        let doc = Document::new(&source).unwrap();
        let tree = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
        let nodes = kernel::selected_nodes(tree.root());
        assert_eq!(nodes.len(), authority.count(), "{name}: default tree count");
        assert_eq!(
            kernel::node_fingerprint(nodes),
            authority.fingerprint(1),
            "{name}: default tree fields/ranges"
        );
        let mut fields = vec![
            name.to_owned(),
            authority.count().to_string(),
            authority.fingerprint(1).to_string(),
        ];
        fields.extend(authority.input_census.map(|n| n.to_string()));
        fields.extend([
            authority.boxed.to_string(),
            authority.text_bytes.to_string(),
        ]);
        for route in [
            kernel::Route::Assemble,
            kernel::Route::Transfer,
            kernel::Route::Clone,
            kernel::Route::Drop,
        ] {
            let repeat = kernel::batch(name, route).unwrap_or(0);
            fields.extend([
                repeat.to_string(),
                if repeat == 0 {
                    "0".to_owned()
                } else {
                    authority.fingerprint(repeat).to_string()
                },
            ]);
        }
        csv.push_str(&fields.join(","));
        csv.push('\n');
    }
    let path = std::path::Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../scripts/phase8-metadata-shapes.csv");
    if std::env::var("MDEDIT_WRITE_METADATA_SHAPES").as_deref() == Ok("1") {
        std::fs::write(&path, &csv).unwrap();
    }
    assert_eq!(
        std::fs::read_to_string(path).unwrap().replace("\r\n", "\n"),
        csv
    );
}

#[test]
fn work_checks_routes_empty_input_zero_overflow_and_preserves_actual_values() {
    use kernel::{Route, Work};
    assert!(Route::parse("").is_err());
    assert!(Route::parse("Assemble").is_err());
    let input =
        profile_metadata_inputs("> # 한🙂\n\n`x\0한🙂`\n\n[a](long-owned-destination \"title\")\n");
    assert_eq!(input.len(), 4);
    assert!(Work::new(&input, 0, Route::Assemble).is_err());
    assert!(Work::new(&input, usize::MAX, Route::Transfer).is_err());
    for route in [Route::Assemble, Route::Transfer, Route::Clone, Route::Drop] {
        let mut work = Work::new(&input, 2, route).unwrap();
        assert!(work.check().is_err());
        let before = work.state();
        assert_eq!(before[0], 8);
        assert_eq!(before[1], 0);
        assert_eq!(work.perform(), 8);
        assert_eq!(work.state()[0], if route == Route::Clone { 8 } else { 0 });
        assert_eq!(work.state()[1], if route == Route::Drop { 0 } else { 8 });
        assert_eq!(work.state()[2..], before[2..]);
        work.check().unwrap();
        let mut empty = Work::new(&[], 1, route).unwrap();
        assert_eq!(empty.perform(), 0);
        assert_eq!(empty.state(), [0; 4]);
        empty.check().unwrap();
    }
}
