class_name PauseMenuTest
extends GdUnitTestSuite

const PAUSE_MENU_SCENE_PATH := "res://src/Scenes/menu/PauseMenu.tscn"


func test_main_menu_button_leads_to_an_existing_scene() -> void:
	var pause_menu: CanvasLayer = auto_free(load(PAUSE_MENU_SCENE_PATH).instantiate())
	add_child(pause_menu)
	var button: Button = pause_menu.get_node("Control/VBoxContainer/MainMenuButton")
	assert_bool(button.pressed.is_connected(Callable(pause_menu, "_on_main_menu_pressed"))).is_true()
	assert_bool(ResourceLoader.exists(pause_menu.MAIN_MENU_SCENE_PATH)).is_true()
