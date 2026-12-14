extends Control

const BuildInfo = preload("res://game/build_info.gd")

func _ready() -> void:
	$VersionLabel.text = BuildInfo.version_string()
