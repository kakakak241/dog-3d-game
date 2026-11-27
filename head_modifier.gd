extends SkeletonModifier3D

var head_angles := Vector3.ZERO
var jaw_open := 0.0
var head_index := -1
var jaw_index := -1

func _process_modification() -> void:
	var sk := get_skeleton()
	if not is_instance_valid(sk):
		return
	if head_index >= 0:
		var pose := sk.get_bone_pose_rotation(head_index)
		sk.set_bone_pose_rotation(head_index, pose * Quaternion.from_euler(head_angles))
	if jaw_index >= 0:
		var pose := sk.get_bone_pose_rotation(jaw_index)
		sk.set_bone_pose_rotation(jaw_index, pose * Quaternion(Vector3.RIGHT, jaw_open))
