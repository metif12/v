import json2 as json

// Regression test: decoding a JSON object or array into a dynamic Any value
// exercises Decoder.any_container_depth in decode_sumtype.v on every entry
// point, so removing that field fails to compile this test.
fn test_decode_any_container_through_all_entry_points() {
	obj := json.decode[json.Any]('{"value":1}')!
	assert obj is map[string]json.Any
	assert (obj as map[string]json.Any)['value']!.int() == 1

	arr := json.decode[json.Any]('[1,2]')!
	assert arr is []json.Any
	assert (arr as []json.Any).map(it.int()) == [1, 2]

	std := json.decode_standard[json.Any]('{"value":1}')!
	assert std is map[string]json.Any
	assert (std as map[string]json.Any)['value']!.int() == 1

	five := json.decode_json5[json.Any]('{ value: 1, }')!
	assert five is map[string]json.Any
	assert (five as map[string]json.Any)['value']!.int() == 1
}
