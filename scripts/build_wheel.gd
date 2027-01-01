extends Control

const FIRST:=-PI*.47
const ACTIVE:=Color("cb4025")
const PAPER:=Color("f7ece0")
const RUST_RED:=Color("b93720")
var ui
var icons:=Node2D.new()
var images:Array[Texture2D]=[]
var rows:Array=[]
var initial:=0
var planning:=true
var selected:=-1
var finger:=-50
var from_button:=false
var moved:=false
var start:=Vector2.ZERO

func setup(owner_ui):
	ui=owner_ui
	mouse_filter=Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat:=ShaderMaterial.new()
	mat.shader=load("res://shaders/build_icons.gdshader")
	icons.material=mat
	icons.draw.connect(draw_icons)
	add_child(icons)
	icons.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

func reset():
	configure(ui.game.arena.catalog,ui.game.arena.mode,true)

func configure(entries:Array,index:=0,build:=false):
	rows=entries
	planning=build
	images.clear()
	for row in rows:
		if build:images.append(load("res://interface/piece_"+row.icon+".png"))
		elif row.icon.begins_with("@"):images.append(ui.game.pack.icons[row.icon.substr(1)])
		else:images.append(load("res://interface/"+row.icon+".png"))
	initial=index
	selected=index
	finger=-50
	moved=false
	redraw_all()
func redraw_all():
	queue_redraw()
	icons.queue_redraw()
func center()->Vector2:return Vector2(size.x*.5,(size.y-78.)*.5)
func radius()->float:return minf((size.y-112.)*.468,size.x*.44)
func index_at(p:Vector2,extended:=false)->int:
	var delta:=p-center()
	var d:=delta.length()/radius()
	if d<(.31 if extended else .61) or (not extended and d>1.08):return -1
	return posmod(roundi((delta.angle()-FIRST)*images.size()/TAU),images.size())
func position_at(i:int)->Vector2:
	return center()+Vector2.from_angle(FIRST+i*TAU/images.size())*radius()*.832

func begin(id:int,p:Vector2,button:=false):
	if finger!=-50:return
	finger=id
	moved=false
	from_button=button
	start=p
	if not button:motion(id,p)
func motion(id:int,p:Vector2):
	if finger!=-50 and finger!=id:return
	if finger==-50 and id!=-1:return
	if from_button and finger!=-50 and not moved:
		if p.distance_to(start)<13.:return
		moved=true
	var i:=index_at(p,finger!=-50 and not from_button)
	if i!=selected:
		selected=i
		redraw_all()
func finish(id:int):
	if id!=finger:return
	finger=-50
	if from_button and not moved:return
	var pick:=selected
	if pick<0:
		ui.close()
		return
	var row:Dictionary=rows[pick]
	if not row.get("enabled",true):
		ui.game.flash(row.detail)
		return
	ui.close()
	if planning:
		ui.game.arena.mode=pick
		ui.game.arena.transmit()
	else:ui.game.arena.menu.execute(row.command)

func segment(c:Vector2,r:float,angle:float,step:float):
	var polygon:=PackedVector2Array()
	for j in 13:polygon.append(c+Vector2.from_angle(angle+step*(j/12.-.5))*r*1.036)
	for j in range(12,-1,-1):polygon.append(c+Vector2.from_angle(angle+step*(j/12.-.5))*r*.644)
	draw_colored_polygon(polygon,ACTIVE if rows[selected].get("enabled",true) else Color("d5cec4"))

func draw_icons():
	if not visible or rows[0].has("rounds"):return
	var r:=radius()
	for i in images.size():
		var side:=r*(.237 if i==selected else .202)*clampf(15./images.size(),1.,1.44)
		icons.draw_texture_rect(images[i],Rect2(position_at(i)-Vector2.ONE*side*.5,Vector2.ONE*side),false,(PAPER if i==selected else RUST_RED) if rows[i].get("enabled",true) else Color("938d84"))
	var i:int=selected if selected>=0 else initial
	var side:=r*.455
	icons.draw_texture_rect(images[i],Rect2(center()-Vector2(side*.5,r*.585),Vector2.ONE*side),false,Color("ce4836aa"))

func _draw():
	if not visible or not ui.game.arena:return
	var c:=center()
	var r:=radius()
	var step:=TAU/images.size()
	draw_circle(c,r*.652,Color("14121155"))
	draw_arc(c,r*.828,0.,TAU,200,PAPER,r*.344,true)
	if selected>=0:segment(c,r,FIRST+step*selected,step)
	var row:Dictionary=rows[selected if selected>=0 else initial]
	if row.has("rounds"):
		for i in rows.size():
			var at:=position_at(i)
			var tone:=Color.WHITE if rows[i].enabled else Color(.63,.63,.63,.6)
			var side:=r*(.311 if i==selected else .274)
			draw_texture_rect(images[i],Rect2(at-Vector2.ONE*side*.5,Vector2.ONE*side),false,tone)
			var badge:=at+Vector2(r*.108,r*.089)
			var amount:=str(int(rows[i].rounds))
			var w:=maxf(r*.118,amount.length()*r*.055)
			draw_rect(Rect2(badge-Vector2(w,r*.101)*.5,Vector2(w,r*.101)),Color("242324ea"))
			ui_text(amount,badge,int(r*.086),PAPER)
		draw_texture_rect(images[selected if selected>=0 else initial],Rect2(c-Vector2(.21,.585)*r,Vector2.ONE*r*.42),false)
	var sz:=int(r*.138)
	while sz>16 and ui.face.get_string_size(row.title,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>r*1.18:sz-=1
	ui_text(row.title,c+Vector2(0,-r*.066),sz,PAPER)
	var info_size:=int(r*.071)
	for j in row.desc.size():
		ui_text(row.desc[j],c+Vector2(0,r*(.081+j*.084)),info_size,Color("ded6c9"))
	if not planning:
		ui_text(row.detail,c+Vector2(0,r*.423),int(r*.069),Color("d9d1c2") if row.enabled else Color("ff9577"))
		return
	var count:int=ui.game.pack.count("wood")
	var cost:="%d × Дерево  (%s)"%[int(row.wood),str(count)]
	ui_text(cost,c+Vector2(0,r*.423),int(r*.062),Color("d9d1c2") if count>=int(row.wood) else Color("ff795c"))
func ui_text(t:String,p:Vector2,sz:int,color:Color):
	var font:Font=ui.face
	while sz>12 and font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x>radius()*1.12:sz-=1
	var w:=font.get_string_size(t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz).x
	var pos:=p+Vector2(-w*.5,sz*.34)
	draw_string_outline(font,pos, t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,3,Color(0,0,0,.35))
	draw_string(font,pos,t,HORIZONTAL_ALIGNMENT_LEFT,-1,sz,color)
