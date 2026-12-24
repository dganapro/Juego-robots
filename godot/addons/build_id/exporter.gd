@tool
extends EditorExportPlugin
## Graba build_id.json en TODA exportación (editor, consola o CI). La huella sale del código,
## no de la fecha: la app de Windows y la web hechas del mismo commit pueden jugar juntas.

func _get_name() -> String:
	return "BuildId"

func _export_begin(_features: PackedStringArray, _is_debug: bool, _path: String, _flags: int) -> void:
	var info: Dictionary = {"id": fingerprint(), "date": Time.get_datetime_string_from_system(true)}
	add_file("res://build_id.json", JSON.stringify(info).to_utf8_buffer(), false)

static func fingerprint() -> String:
	var files: PackedStringArray = []
	for d: String in ["res://scripts", "res://autoloads", "res://data"]:
		_collect(d, files)
	files.sort()
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	for f: String in files:
		# De los .tres solo cuenta el nombre: Godot los reescribe al compilar (0.50 → 0.5) y el
		# .exe y la web del mismo commit saldrían distintos. Los valores los aplica el anfitrión.
		# Sin fin de línea de Windows: el mismo commit da la misma huella en cualquier equipo.
		var body: String = FileAccess.get_file_as_string(f).replace("\r", "") if f.ends_with(".gd") else ""
		ctx.update((f + "\n" + body).to_utf8_buffer())
	return ctx.finish().hex_encode().left(10)

static func _collect(dir: String, out: PackedStringArray) -> void:
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), out)
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") or f.ends_with(".tres"):
			out.append(dir.path_join(f))
