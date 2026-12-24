class_name ApplicationSettings
extends RefCounted

enum Speed { NORMAL, DOUBLE, QUADRUPLE }

var speed: Speed = Speed.NORMAL
var reduced_motion := false
