class_name PaintLayer
extends Node2D
## Çizimi ana betiğe devreden basit katman.
## Katmanların sahne ağacındaki sırası çizim sırasını (derinliği) belirler.

var painter: Callable


func _draw() -> void:
	if painter.is_valid():
		painter.call(self)
