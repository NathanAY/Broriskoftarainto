extends CanvasLayer
class_name RunEndScreen

@onready var label: Label = $Control/VBoxContainer/Label
@onready var new_run_button: Button = $Control/VBoxContainer/NewRunButton
@onready var exit_button: Button = $Control/VBoxContainer/ExitButton


@onready var report_row: HBoxContainer = $Control/VBoxContainer/ReportRow
@onready var enemy_icon: TextureRect = $Control/VBoxContainer/ReportRow/EnemyIcon
@onready var report_label: Label = $Control/VBoxContainer/ReportRow/ReportLabel


## Shows who killed the player, with what, and for how much. No report (a win)
## leaves the row hidden.
func show_death_report(report: DeathReport) -> void:
    if report == null:
        return
    enemy_icon.texture = report.enemy_texture
    enemy_icon.visible = report.enemy_texture != null
    report_label.text = "Killed by %s\nWeapon: %s\nDamage: %d" % [
        report.enemy_name, report.weapon_name, roundi(report.damage)]
    report_row.visible = true


func _ready():
    new_run_button.pressed.connect(_on_new_run_pressed)
    exit_button.pressed.connect(_on_exit_pressed)
    get_tree().paused = true

func _on_new_run_pressed():
    # The tree is paused by this screen; menus use PROCESS_MODE_ALWAYS so they
    # work while paused, but the game scene does not -> unpause before leaving.
    get_tree().paused = false
    get_tree().change_scene_to_file("res://src/Scenes/menu/CharacterSelect.tscn")

func _on_exit_pressed():
    get_tree().quit()
