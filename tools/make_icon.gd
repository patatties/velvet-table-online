extends SceneTree
## Genereert het Velvet Table-icoon uit de huisstijl "Emerald Salon":
##   godot_console --headless --path . --script tools/make_icon.gd
## Schrijft assets/icon/velvet_table.ico (16/24/32/48/64/128/256 px) en assets/icon/icon.png (256 px).
## Op 128 en 256 px het embleem uit assets/brand/set, transparant rondom. Kleiner krijgt een
## eigen, vettere tekening (tools/brand/brand_art.gd: 32-64 px VT, 16-24 px alleen de V), zodat het leesbaar blijft.

const BrandArt = preload("res://tools/brand/brand_art.gd")
const MakeBrand = preload("res://tools/brand/make_brand.gd")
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

## Icoon op `px` pixels: klein uit SVG (8x overbemonsterd), groot uit de master, gecentreerd in een vierkant.
static func render(px: int) -> Image:
	var img: Image
	if px <= 64:
		img = Image.new()
		img.load_svg_from_string(BrandArt.icon_small_svg(px), px * 8 / 1024.0)
		img.convert(Image.FORMAT_RGBA8)
	else:
		var name := "embleem"
		var art := Image.load_from_file(ProjectSettings.globalize_path("res://assets/brand/set/velvet_table_%s.png" % name))
		art.convert(Image.FORMAT_RGBA8)
		art = art.get_region(art.get_used_rect())
		var side := maxi(art.get_width(), art.get_height())
		img = Image.create(side, side, false, Image.FORMAT_RGBA8)
		img.blit_rect(art, Rect2i(Vector2i.ZERO, art.get_size()), (img.get_size() - art.get_size()) / 2)
	return MakeBrand._resized(img, px, px)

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
