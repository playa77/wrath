# Version: 0.3.0-dev | 2027-01-01
## Outfitter stock panel (Plan 2 T9): lists the stock 12 rows at a time,
## preserving the shop's global numbering so row labels map to shop.buy
## item numbers. Inherits the HUD-root theme; no ui_style dependency.
extends PanelContainer

const PAGE_SIZE := 12
const ITEM_REGISTRIES := ["items", "tonics", "folio_items", "valuables"]

var _names: Dictionary = {}
var _rows: Array = []
var _page_info: Dictionary = {"page": 0, "pages": 1, "total": 0}
var _built := false
var _rows_box: VBoxContainer
var _page_label: Label


func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var layout := VBoxContainer.new()
	layout.name = "Layout"
	add_child(layout)
	_rows_box = VBoxContainer.new()
	_rows_box.name = "Rows"
	layout.add_child(_rows_box)
	_page_label = Label.new()
	_page_label.name = "PageLabel"
	layout.add_child(_page_label)


## Build the item-id -> display-name map from the item-family registries.
func configure(regs: Dictionary) -> void:
	_names.clear()
	for registry_name in ITEM_REGISTRIES:
		var doc_v: Variant = regs.get("registries/%s.json" % registry_name, null)
		if typeof(doc_v) != TYPE_DICTIONARY:
			doc_v = regs.get("%s.json" % registry_name, null)
		if typeof(doc_v) != TYPE_DICTIONARY:
			continue
		var rows_v: Variant = (doc_v as Dictionary).get("rows", [])
		if typeof(rows_v) != TYPE_ARRAY:
			continue
		for row_v in (rows_v as Array):
			if typeof(row_v) != TYPE_DICTIONARY:
				continue
			var row: Dictionary = row_v
			if row.has("id"):
				var ident := str(row["id"])
				_names[ident] = str(row.get("name", ident))


## Render one 12-row page of projection["stock"] (item ids).
func bind(
	projection: Dictionary, stock_rows: Dictionary, page: int = 0
) -> void:
	_ensure_built()
	var stock_v: Variant = projection.get("stock", [])
	var stock: Array = stock_v if typeof(stock_v) == TYPE_ARRAY else []
	var total := stock.size()
	var pages := maxi(1, int(ceili(float(total) / float(PAGE_SIZE))))
	var current_page := maxi(0, page)
	var start := current_page * PAGE_SIZE
	var stop := mini(start + PAGE_SIZE, total)
	_rows = []
	for i in range(start, stop):
		var item_id := str(stock[i])
		var row_no := i + 1
		var meta := _metadata_for(stock_rows, row_no, item_id)
		var name := str(_names.get(item_id, ""))
		if name == "":
			var meta_name := str(meta.get("name", ""))
			name = meta_name if meta_name != "" else item_id
		var label := "[%d] %s" % [row_no, name]
		if meta.has("cost"):
			label += " $%d" % int(meta["cost"])
		_rows.append(label)
	_page_info = {"page": current_page, "pages": pages, "total": total}
	_page_label.text = "Page %d/%d" % [current_page + 1, pages]
	_rebuild_labels()


func rows() -> Array:
	return _rows.duplicate()


func page_info() -> Dictionary:
	return _page_info.duplicate()


func page_label_text() -> String:
	_ensure_built()
	return _page_label.text


func _metadata_for(
	stock_rows: Dictionary, row_no: int, item_id: String
) -> Dictionary:
	for key in [row_no, str(row_no), float(row_no), item_id]:
		if stock_rows.has(key):
			var row_v: Variant = stock_rows[key]
			if typeof(row_v) == TYPE_DICTIONARY:
				return row_v
	return {}


func _rebuild_labels() -> void:
	for child in _rows_box.get_children():
		_rows_box.remove_child(child)
		child.free()
	for label_text in _rows:
		var label := Label.new()
		label.text = str(label_text)
		_rows_box.add_child(label)
