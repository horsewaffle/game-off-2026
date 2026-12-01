class_name Stairs
extends Node3D

var locked: bool = true

func unlock():
	find_child("Label").text = "STAIRS"
	locked = false
