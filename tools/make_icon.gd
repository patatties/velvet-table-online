extends SceneTree
## Genereert het Velvet Table-icoon uit de huisstijl (tools/brand/brand_art.gd: fluwelen tegel met het embleem):
##   godot_console --headless --path . --script tools/make_icon.gd
## Schrijft assets/icon/velvet_table.ico (16/24/32/48/64/128/256 px) en assets/icon/icon.png (256 px).
## Elk formaat wordt direct uit SVG gerenderd. Kleine formaten krijgen een eigen, vettere tekening
## (16-24 px: alleen de V, 32-48 px: V met T, vanaf 64 px het volledige embleem), zodat ze leesbaar blijven.

const BrandArt = preload("res://tools/brand/brand_art.gd")
const OUT_DIR := "res://assets/icon"
const SIZES := [16, 24, 32, 48, 64, 128, 256]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var images := {}
	for s in SIZES:
		images[s] = render(s)
	images[256].save_png(OUT_DIR + "/icon.png")
	var ico := _build_ico(images)
	var f := FileAccess.open(OUT_DIR + "/velvet_table.ico", FileAccess.WRITE)
	f.store_buffer(ico)
	f.close()
	print("icoon geschreven: %d bytes" % ico.size())
	quit(0)

## Icoon op `px` pixels, direct uit de SVG (4x overbemonsterd en verkleind voor zachte randen op kleine formaten).
static func render(px: int) -> Image:
	var svg := BrandArt.icon_svg(BrandArt.icon_tier(px))
	var over := 4 if px <= 64 else 1
	var img := Image.new()
	img.load_svg_from_string(svg, px * over / 1024.0)
	img.convert(Image.FORMAT_RGBA8)
	if over > 1:
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
	return img
func _build_ico(images: Dictionary) -> PackedByteArray:
	var out := PackedByteArray()
	var sizes: Array = images.keys()
	sizes.sort()
	var blobs: Array = []
	for s in sizes:
		var im: Image = images[s]
		if s >= 256:
			blobs.append(im.save_png_to_buffer())
		else:
			blobs.append(_bmp_dib(im))
	var header := PackedByteArray()
	header.resize(6)
	header.encode_u16(0, 0)
	header.encode_u16(2, 1)
	header.encode_u16(4, sizes.size())
	out.append_array(header)
	var offset := 6 + 16 * sizes.size()
	for i in sizes.size():
		var s: int = sizes[i]
		var e := PackedByteArray()
		e.resize(16)
		e[0] = 0 if s >= 256 else s
		e[1] = 0 if s >= 256 else s
		e[2] = 0
		e[3] = 0
		e.encode_u16(4, 1)
		e.encode_u16(6, 32)
		e.encode_u32(8, blobs[i].size())
		e.encode_u32(12, offset)
		offset += blobs[i].size()
		out.append_array(e)
	for b in blobs:
		out.append_array(b)
	return out

## ICO-DIB: BITMAPINFOHEADER (hoogte x2), BGRA onderaan-begin, plus AND-masker.
func _bmp_dib(im: Image) -> PackedByteArray:
	var w := im.get_width()
	var h := im.get_height()
	var d := PackedByteArray()
	d.resize(40)
	d.encode_u32(0, 40)
	d.encode_s32(4, w)
	d.encode_s32(8, h * 2)
	d.encode_u16(12, 1)
	d.encode_u16(14, 32)
	d.encode_u32(20, w * h * 4)
	for y in range(h - 1, -1, -1):
		for x in w:
			var col := im.get_pixel(x, y)
			d.append(int(round(col.b * 255.0)))
			d.append(int(round(col.g * 255.0)))
			d.append(int(round(col.r * 255.0)))
			d.append(int(round(col.a * 255.0)))
	var row_bytes := ((w + 31) / 32) * 4
	var mask := PackedByteArray()
	mask.resize(row_bytes * h)
	d.append_array(mask)
	return d
