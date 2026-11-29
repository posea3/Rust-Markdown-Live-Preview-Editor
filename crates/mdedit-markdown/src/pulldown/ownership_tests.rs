use super::ownership::{Counters, Field, Representation, describe, measure};
use pulldown_cmark::CowStr;

#[test]
fn representation_counts_and_nested_observers_are_independent() {
    let outer = Counters::default();
    let inner = Counters::default();
    for (value, representation, expected) in [
        (CowStr::Borrowed("abc"), Representation::Borrowed, "abc"),
        (CowStr::from('한'), Representation::Inlined, "한"),
        (
            CowStr::Boxed("owned long value beyond inline capacity".into()),
            Representation::Boxed,
            "owned long value beyond inline capacity",
        ),
    ] {
        let shape = describe(&value);
        assert_eq!(shape.representation, representation);
        let result = measure(Some(&outer), Field::InlineCode, shape, || {
            let nested = CowStr::Borrowed("inner");
            let result = measure(Some(&inner), Field::Heading, describe(&nested), || {
                nested.to_string()
            });
            assert_eq!(result, "inner");
            value.to_string()
        });
        assert_eq!(result, expected);
        let observed = outer.get(Field::InlineCode, representation);
        assert_eq!(observed.calls, 1);
        assert_eq!(observed.input_bytes, expected.len());
        assert_eq!(observed.output_capacity, result.capacity());
    }
    assert_eq!(inner.get(Field::Heading, Representation::Borrowed).calls, 3);
    assert_eq!(outer.nonzero_cells(), 3);
    assert_eq!(inner.nonzero_cells(), 1);
}
