#![cfg(all(feature = "payload-diagnostics", feature = "child-payload-profiling"))]
use mdedit_core::Document;
use mdedit_markdown::{
    MarkdownDialect, MarkdownParser, PulldownCmarkParser, ReferenceStorageModel, SyntaxLinkType,
    profile_pack_reference, profile_prepare_reference, profile_reference_storage_cost,
    profile_reference_storage_layout,
};
use pulldown_cmark::{CowStr, InlineStr};
use stats_alloc::{INSTRUMENTED_SYSTEM, Region, StatsAlloc};
use std::alloc::System;
#[global_allocator]
static COUNTER: &StatsAlloc<System> = &INSTRUMENTED_SYSTEM;
#[path = "../examples/support/phase8_fixture.rs"]
mod fixture;

// One serial test owns the global allocator observation window.
#[test]
fn packed_reference_keeps_every_kind_and_owned_value_without_an_extra_request() {
    static EMPTY: ReferenceStorageModel =
        ReferenceStorageModel::empty(SyntaxLinkType::WikiLink { has_alias: true });
    const KIND: SyntaxLinkType = EMPTY.kind();
    assert_eq!(KIND, SyntaxLinkType::WikiLink { has_alias: true });
    assert_eq!(EMPTY.as_str(), "");
    assert_ne!(EMPTY, ReferenceStorageModel::empty(SyntaxLinkType::Inline));
    let inline_value = profile_pack_reference(profile_prepare_reference(
        SyntaxLinkType::Inline,
        CowStr::Borrowed("same"),
        true,
    ));
    let heap_value = profile_pack_reference(profile_prepare_reference(
        SyntaxLinkType::Inline,
        CowStr::Borrowed("same"),
        false,
    ));
    assert_eq!(inline_value, heap_value);
    assert_eq!(format!("{inline_value:?}"), format!("{heap_value:?}"));
    assert_eq!(inline_value.census(), [1, 0, 4, 0]);
    assert_eq!(heap_value.census(), [0, 1, 0, 4]);
    let layout = profile_reference_storage_layout();
    if cfg!(target_pointer_width = "64") {
        assert_eq!(layout.reference_bytes, 24);
        assert_eq!(layout.legacy_link_bytes, 80);
        assert_eq!(layout.packed_link_bytes, 72);
        assert_eq!(layout.legacy_metadata_bytes, 88);
        assert_eq!(layout.packed_metadata_bytes, 80);
    }
    assert_eq!(layout.current_public_link_bytes, layout.packed_link_bytes);
    assert_eq!(
        layout.current_public_metadata_bytes,
        layout.packed_metadata_bytes
    );
    for kind in [
        SyntaxLinkType::Inline,
        SyntaxLinkType::Reference,
        SyntaxLinkType::ReferenceUnknown,
        SyntaxLinkType::Collapsed,
        SyntaxLinkType::CollapsedUnknown,
        SyntaxLinkType::Shortcut,
        SyntaxLinkType::ShortcutUnknown,
        SyntaxLinkType::Autolink,
        SyntaxLinkType::Email,
        SyntaxLinkType::WikiLink { has_alias: false },
        SyntaxLinkType::WikiLink { has_alias: true },
    ] {
        for value in [
            "",
            "a",
            "a\0b",
            "1234567",
            "12345678",
            "123456789012345",
            "1234567890123456",
            "한글🙂abcde",
            "한글🙂abcdex",
            "long boxed reference beyond inline capacity",
        ] {
            for inline in [false, true] {
                let mut inputs = vec![CowStr::Borrowed(value), CowStr::Boxed(value.into())];
                if let Ok(value) = InlineStr::try_from(value) {
                    inputs.push(CowStr::Inlined(value));
                }
                for input in inputs {
                    let prepared = profile_prepare_reference(kind, input, inline);
                    let is_inline = prepared.is_inline();
                    assert_eq!(is_inline, inline && value.len() <= 15);
                    let pointer = prepared.as_str().as_ptr();
                    let region = Region::new(&INSTRUMENTED_SYSTEM);
                    let packed = profile_pack_reference(prepared);
                    let packing = region.change();
                    assert_eq!(
                        packing.allocations + packing.reallocations + packing.deallocations,
                        0
                    );
                    assert_eq!(packed.kind(), kind);
                    assert_eq!(packed.as_str(), value);
                    if !is_inline {
                        assert_eq!(packed.as_str().as_ptr(), pointer);
                    }
                    let region = Region::new(&INSTRUMENTED_SYSTEM);
                    let clone = packed.clone();
                    let cloning = region.change();
                    assert_eq!(
                        cloning.allocations,
                        usize::from(!is_inline && !value.is_empty())
                    );
                    assert_eq!(cloning.reallocations, 0);
                    assert_eq!(cloning.deallocations, 0);
                    assert_eq!(clone, packed);
                    if !is_inline && !value.is_empty() {
                        assert_ne!(clone.as_str().as_ptr(), packed.as_str().as_ptr());
                    }
                    drop(packed);
                    assert_eq!(clone.kind(), kind);
                    assert_eq!(clone.as_str(), value);
                }
            }
        }
        let source = "한🙂 owned".to_owned();
        let packed = profile_pack_reference(profile_prepare_reference(
            kind,
            CowStr::Borrowed(&source),
            true,
        ));
        let clone = packed.clone();
        drop(source);
        drop(packed);
        assert_eq!(clone.as_str(), "한🙂 owned");
        let mut reserved = String::with_capacity(128);
        reserved.clear();
        let empty = profile_pack_reference(profile_prepare_reference(
            kind,
            CowStr::Boxed(reserved.into_boxed_str()),
            true,
        ));
        assert_eq!(empty.kind(), kind);
        assert_eq!(empty.as_str(), "");
    }
    let large_source = "한🙂".repeat(131072);
    let input =
        profile_prepare_reference(SyntaxLinkType::Email, CowStr::Borrowed(&large_source), true);
    let pointer = input.as_str().as_ptr();
    let region = Region::new(&INSTRUMENTED_SYSTEM);
    let large = profile_pack_reference(input);
    let counts = region.change();
    assert_eq!(
        counts.allocations + counts.reallocations + counts.deallocations,
        0
    );
    assert_eq!(large.as_str().as_ptr(), pointer);
    drop(large_source);
    assert_eq!(large.as_str().len(), 7 * 131072);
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
        let f = fixture::Fixture::from_name(name).unwrap();
        assert_eq!(f.name(), name);
        let source = f.source();
        let doc = Document::new(&source).unwrap();
        let tree = PulldownCmarkParser.parse(&doc.snapshot(), &MarkdownDialect::obsidian());
        let cost = profile_reference_storage_cost(&tree);
        let census = mdedit_markdown::payload_profile::inspect(&tree);
        assert_eq!(cost.nodes, census.nodes);
        assert_eq!(cost.metadata_boxes, census.metadata_boxes);
        assert_eq!(
            cost.legacy_metadata_bytes,
            layout.legacy_metadata_bytes * cost.metadata_boxes
        );
        assert_eq!(
            cost.packed_metadata_bytes,
            layout.packed_metadata_bytes * cost.metadata_boxes
        );
        assert_eq!(
            cost.projected_bytes_saved,
            cost.legacy_metadata_bytes - cost.packed_metadata_bytes
        );
        assert_eq!(cost.additional_requests, 0);
        println!(
            "REFERENCE,{name},{},{},{},{},{},{},{},{},{}",
            cost.nodes,
            cost.metadata_boxes,
            layout.legacy_link_bytes,
            layout.packed_link_bytes,
            layout.legacy_metadata_bytes,
            layout.packed_metadata_bytes,
            cost.additional_requests,
            cost.projected_bytes_saved,
            census.metadata_bytes
        );
    }
}
