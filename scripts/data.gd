extends RefCounted
# These offsets only address the application-owned files inside res://models.
var meta: Dictionary
var _file: FileAccess

func _init(stem: String):
	var path := "res://models/" + stem
	meta = JSON.parse_string(FileAccess.get_file_as_string(path + ".json"))
	_file = FileAccess.open(path + ".bin", FileAccess.READ)
	assert(_file != null)

func bytes(location: Array) -> PackedByteArray:
	_file.seek(int(location[0]))
	var block := _file.get_buffer(int(location[1]))
	if location.size() == 3:
		return block.decompress(int(location[2]),FileAccess.COMPRESSION_ZSTD)
	return block

func floats(location: Array) -> PackedFloat32Array:
	return bytes(location).to_float32_array()

func _packed(location: Array, kind: int, stride: int) -> Variant:
	var header := PackedByteArray()
	header.resize(8)
	header.encode_u32(0, kind)
	header.encode_u32(4, int(location[-1]) / stride)
	header.append_array(bytes(location))
	return bytes_to_var(header)

func vec3(location: Array) -> PackedVector3Array:
	return _packed(location, TYPE_PACKED_VECTOR3_ARRAY, 12)

func vec2(location: Array) -> PackedVector2Array:
	return _packed(location, TYPE_PACKED_VECTOR2_ARRAY, 8)

func mesh(spec: Dictionary, mat: Material = null) -> ArrayMesh:
	var geometry := ArrayMesh.new()
	geometry.resource_name = spec.get("name", "Island")
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = vec3(spec.v)
	arr[Mesh.ARRAY_NORMAL] = vec3(spec.n)
	arr[Mesh.ARRAY_TEX_UV] = vec2(spec.uv)
	if spec.has("uv2"):
		arr[Mesh.ARRAY_TEX_UV2] = vec2(spec.uv2)
	if spec.has("colors"):
		arr[Mesh.ARRAY_COLOR] = _packed(spec.colors, TYPE_PACKED_COLOR_ARRAY, 16)
	if spec.has("bones"):
		arr[Mesh.ARRAY_BONES] = bytes(spec.bones).to_int32_array()
		arr[Mesh.ARRAY_WEIGHTS] = floats(spec.weights)
	for block in spec.idx:
		if int(block[1]) <= 0:
			continue
		arr[Mesh.ARRAY_INDEX] = bytes(block).to_int32_array()
		geometry.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		if mat:
			geometry.surface_set_material(geometry.get_surface_count()-1, mat)
	return geometry

static func pose(a: PackedFloat32Array, i: int = 0) -> Transform3D:
	return Transform3D(Vector3(a[i], a[i+4], a[i+8]), Vector3(a[i+1], a[i+5], a[i+9]), Vector3(a[i+2], a[i+6], a[i+10]), Vector3(a[i+3], a[i+7], a[i+11]))
